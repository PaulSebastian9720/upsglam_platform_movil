package ups.psn.jcr.perfiles;

import java.util.UUID;

import io.r2dbc.spi.Readable;
import org.springframework.r2dbc.core.DatabaseClient;
import org.springframework.stereotype.Repository;
import reactor.core.publisher.Mono;

/**
 * Consultas de perfiles. Los contadores se calculan en la propia consulta y solo cuentan las
 * publicaciones que {@code actor} puede ver: las públicas y, si el perfil es el propio, también
 * las privadas.
 */
@Repository
public class PerfilesRepository {

	private static final String PERFIL = """
			select p.id, p.usuario, p.nombre, p.descripcion, p.avatar_url,
			       (select u.email from auth.users u where u.id = p.id and :con_correo) as correo,
			       (select count(*) from public.publicaciones pu
			         where pu.autor_id = p.id and (not pu.privada or pu.autor_id = :actor)) as publicaciones,
			       (select count(*) from public.me_gusta mg
			         join public.publicaciones pu on pu.id = mg.publicacion_id
			         where pu.autor_id = p.id and (not pu.privada or pu.autor_id = :actor)) as me_gusta,
			       (select count(*) from public.seguidores s where s.seguido_id = p.id) as seguidores,
			       exists (select 1 from public.seguidores s
			                where s.seguidor_id = :actor and s.seguido_id = p.id) as lo_sigo
			  from public.perfiles p
			 where p.id = :id
			""";

	private final DatabaseClient baseDeDatos;

	public PerfilesRepository(DatabaseClient baseDeDatos) {
		this.baseDeDatos = baseDeDatos;
	}

	/** Perfil de {@code id} visto por {@code actor}; incluye el correo solo si se pide. */
	Mono<FilaPerfil> buscar(UUID id, UUID actor, boolean conCorreo) {
		return baseDeDatos.sql(PERFIL)
				.bind("id", id)
				.bind("actor", actor)
				.bind("con_correo", conCorreo)
				.map(PerfilesRepository::aFila)
				.one();
	}

	/** Indica si el usuario ya existe, sin distinguir mayúsculas. */
	Mono<Boolean> existeUsuario(String usuario) {
		return baseDeDatos.sql("select exists (select 1 from public.perfiles where lower(usuario) = lower(:usuario))")
				.bind("usuario", usuario)
				.map(fila -> Boolean.TRUE.equals(fila.get(0, Boolean.class)))
				.one();
	}

	/**
	 * Actualiza solo los campos recibidos del perfil del propio usuario.
	 *
	 * @return el número de filas modificadas: 0 si el perfil no existe
	 */
	Mono<Long> actualizar(UUID id, String nombre, String descripcion) {
		DatabaseClient.GenericExecuteSpec consulta = baseDeDatos
				.sql("""
						update public.perfiles
						   set nombre = coalesce(:nombre, nombre),
						       descripcion = coalesce(:descripcion, descripcion)
						 where id = :id
						""")
				.bind("id", id);
		consulta = nombre == null ? consulta.bindNull("nombre", String.class) : consulta.bind("nombre", nombre);
		consulta = descripcion == null ? consulta.bindNull("descripcion", String.class)
				: consulta.bind("descripcion", descripcion);
		return consulta.fetch().rowsUpdated();
	}

	/**
	 * Guarda la URL del avatar nuevo y devuelve, en la misma sentencia, la que había antes. La fila
	 * se bloquea mientras se lee, de modo que dos cambios simultáneos no comparten el mismo avatar
	 * anterior.
	 *
	 * @return el avatar anterior (con {@code url} nula si no había), o vacío si el perfil no existe
	 */
	Mono<AvatarAnterior> cambiarAvatar(UUID id, String url) {
		return baseDeDatos.sql("""
				with anterior as (
				  select avatar_url from public.perfiles where id = :id for update
				)
				update public.perfiles p
				   set avatar_url = :url
				  from anterior
				 where p.id = :id
				returning anterior.avatar_url as anterior
				""")
				.bind("id", id)
				.bind("url", url)
				.map(fila -> new AvatarAnterior(fila.get("anterior", String.class)))
				.one();
	}

	private static FilaPerfil aFila(Readable fila) {
		return new FilaPerfil(
				fila.get("id", UUID.class),
				fila.get("usuario", String.class),
				fila.get("nombre", String.class),
				fila.get("correo", String.class),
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
