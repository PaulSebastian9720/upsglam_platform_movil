package ups.psn.jcr.social;

import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.UUID;

import io.r2dbc.spi.Readable;
import org.springframework.r2dbc.core.DatabaseClient;
import org.springframework.stereotype.Repository;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.Cursor;

/**
 * Consultas de seguidores. Seguir y dejar de seguir son una sola sentencia que modifica la relación
 * y devuelve el perfil resultante. Ese perfil no lee el total de seguidores de la instantánea de la
 * sentencia, que podría no incluir el cambio de otra solicitud simultánea del mismo usuario: cuenta
 * solo a los demás seguidores y suma el del propio usuario cuando corresponde, de modo que
 * {@code seguidores} y {@code loSigo} siempre son coherentes entre sí.
 */
@Repository
public class SeguidoresRepository {

	/**
	 * Columnas del perfil de {@code p}. {@code publicaciones} y {@code meGusta} cuentan solo lo que
	 * {@code :actor} puede ver. {@code seguidores} y {@code lo_sigo} se añaden en cada consulta.
	 */
	private static final String PERFIL = """
			p.id, p.usuario, p.nombre, p.descripcion, p.avatar_url,
			(select count(*) from public.publicaciones pu
			  where pu.autor_id = p.id and (not pu.privada or pu.autor_id = :actor)) as publicaciones,
			(select count(*) from public.me_gusta mg
			  join public.publicaciones pu on pu.id = mg.publicacion_id
			  where pu.autor_id = p.id and (not pu.privada or pu.autor_id = :actor)) as me_gusta
			""";

	private static final String SEGUIDORES_Y_LO_SIGO = """
			(select count(*) from public.seguidores s where s.seguido_id = p.id) as seguidores,
			exists (select 1 from public.seguidores s
			         where s.seguidor_id = :actor and s.seguido_id = p.id) as lo_sigo
			""";

	private final DatabaseClient baseDeDatos;

	public SeguidoresRepository(DatabaseClient baseDeDatos) {
		this.baseDeDatos = baseDeDatos;
	}

	/**
	 * Hace que {@code actor} siga a {@code objetivo}. Es idempotente: si ya lo seguía no se agrega
	 * nada. El total de seguidores cuenta a los demás y suma al propio usuario, que sigue al terminar
	 * la operación aunque otra solicitud simultánea lo haya agregado primero.
	 *
	 * @return el perfil seguido, o vacío si no existe
	 */
	Mono<FilaPerfilSocial> seguir(UUID objetivo, UUID actor) {
		return baseDeDatos.sql("""
				with nuevo as (
				  insert into public.seguidores (seguidor_id, seguido_id)
				  select :actor, p.id from public.perfiles p where p.id = :id
				  on conflict (seguidor_id, seguido_id) do nothing
				  returning seguido_id
				)
				select %s,
				       (select count(*) from public.seguidores s
				         where s.seguido_id = p.id and s.seguidor_id <> :actor) + 1 as seguidores,
				       true as lo_sigo
				  from public.perfiles p
				 where p.id = :id
				""".formatted(PERFIL))
				.bind("id", objetivo)
				.bind("actor", actor)
				.map(SeguidoresRepository::aPerfil)
				.one();
	}

	/**
	 * Hace que {@code actor} deje de seguir a {@code objetivo}. Es idempotente: si no lo seguía no se
	 * elimina nada. El total cuenta solo a los demás seguidores, de modo que no incluye al propio
	 * usuario aunque otra solicitud simultánea lo haya quitado primero.
	 *
	 * @return el perfil, o vacío si no existe
	 */
	Mono<FilaPerfilSocial> dejarDeSeguir(UUID objetivo, UUID actor) {
		return baseDeDatos.sql("""
				with borrado as (
				  delete from public.seguidores
				   where seguidor_id = :actor and seguido_id = :id
				  returning seguido_id
				)
				select %s,
				       (select count(*) from public.seguidores s
				         where s.seguido_id = p.id and s.seguidor_id <> :actor) as seguidores,
				       false as lo_sigo
				  from public.perfiles p
				 where p.id = :id
				""".formatted(PERFIL))
				.bind("id", objetivo)
				.bind("actor", actor)
				.map(SeguidoresRepository::aPerfil)
				.one();
	}

	/** Quienes siguen a {@code actor}, del más reciente al más antiguo y desde la posición del cursor. */
	Flux<FilaSeguimiento> seguidores(UUID actor, Cursor cursor, int cantidad) {
		return lista("""
				select %s, %s, s.creado
				  from public.seguidores s
				  join public.perfiles p on p.id = s.seguidor_id
				 where s.seguido_id = :actor
				""".formatted(PERFIL, SEGUIDORES_Y_LO_SIGO), "s.seguidor_id", actor, cursor, cantidad);
	}

	/** A quienes sigue {@code actor}, del más reciente al más antiguo y desde la posición del cursor. */
	Flux<FilaSeguimiento> seguidos(UUID actor, Cursor cursor, int cantidad) {
		return lista("""
				select %s, %s, s.creado
				  from public.seguidores s
				  join public.perfiles p on p.id = s.seguido_id
				 where s.seguidor_id = :actor
				""".formatted(PERFIL, SEGUIDORES_Y_LO_SIGO), "s.seguido_id", actor, cursor, cantidad);
	}

	private Flux<FilaSeguimiento> lista(String base, String columnaDeOrden, UUID actor, Cursor cursor, int cantidad) {
		String sql = base
				+ (cursor == null ? ""
						: " and (s.creado, " + columnaDeOrden + ") < (cast(:fecha as timestamptz), cast(:cursor as uuid))")
				+ " order by s.creado desc, " + columnaDeOrden + " desc limit :cantidad";
		DatabaseClient.GenericExecuteSpec consulta = baseDeDatos.sql(sql)
				.bind("actor", actor)
				.bind("cantidad", cantidad);
		if (cursor != null) {
			consulta = consulta
					.bind("fecha", cursor.fecha().atOffset(ZoneOffset.UTC))
					.bind("cursor", cursor.id());
		}
		return consulta
				.map(fila -> new FilaSeguimiento(aPerfil(fila), fila.get("creado", OffsetDateTime.class).toInstant()))
				.all();
	}

	private static FilaPerfilSocial aPerfil(Readable fila) {
		return new FilaPerfilSocial(
				fila.get("id", UUID.class),
				fila.get("usuario", String.class),
				fila.get("nombre", String.class),
				fila.get("descripcion", String.class),
				fila.get("avatar_url", String.class),
				numero(fila.get("publicaciones", Long.class)),
				numero(fila.get("me_gusta", Long.class)),
				numero(fila.get("seguidores", Long.class)),
				Boolean.TRUE.equals(fila.get("lo_sigo", Boolean.class)));
	}

	private static long numero(Long valor) {
		return valor == null ? 0 : valor;
	}
}
