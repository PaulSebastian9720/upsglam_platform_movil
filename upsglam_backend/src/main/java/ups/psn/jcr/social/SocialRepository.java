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
 * Consultas de me gusta y comentarios. Toda sentencia incluye la visibilidad de la publicación
 * ({@code not privada} o autor igual al usuario del token) y, en las modificaciones, la propiedad
 * del recurso, de modo que un identificador ajeno nunca revela ni altera una fila. Cada operación
 * es una sola sentencia que también devuelve el total resultante, sin lecturas intermedias.
 */
@Repository
public class SocialRepository {

	private static final String VISIBLE = """
			visible as (
			  select p.id, p.autor_id, p.privada from public.publicaciones p
			   where p.id = :id and (not p.privada or p.autor_id = :actor)
			)
			""";

	private static final String RESUMEN_PUBLICACION = """
			       (select count(*) from visible) as visibles,
			       (select v.autor_id from visible v) as autor_publicacion,
			       (select v.privada from visible v) as privada
			""";

	private final DatabaseClient baseDeDatos;

	public SocialRepository(DatabaseClient baseDeDatos) {
		this.baseDeDatos = baseDeDatos;
	}

	/**
	 * Da el me gusta del usuario. Es idempotente: si ya existía no se agrega nada. El total cuenta
	 * los me gusta de los demás usuarios y suma el del propio usuario, que existe al terminar la
	 * operación aunque otra solicitud simultánea lo haya agregado primero; así el total siempre es
	 * coherente con {@code meGustaMio}.
	 *
	 * @return el resultado, o vacío si la publicación no existe o no es visible para el usuario
	 */
	Mono<ResultadoMeGusta> darMeGusta(UUID publicacion, UUID actor) {
		return baseDeDatos.sql("""
				with %s, nuevo as (
				  insert into public.me_gusta (publicacion_id, usuario_id)
				  select v.id, :actor from visible v
				  on conflict (publicacion_id, usuario_id) do nothing
				  returning publicacion_id
				)
				select (select count(*) from nuevo) as cambios,
				       (select count(*) from public.me_gusta
				         where publicacion_id = :id and usuario_id <> :actor) + 1 as me_gusta,
				%s""".formatted(VISIBLE, RESUMEN_PUBLICACION))
				.bind("id", publicacion)
				.bind("actor", actor)
				.map(SocialRepository::aResultadoMeGusta)
				.one()
				.filter(resultado -> resultado.visible())
				.map(ResultadoFila::resultado);
	}

	/**
	 * Quita el me gusta del usuario. Es idempotente: si no existía no se elimina nada. El total
	 * cuenta solo los me gusta de los demás usuarios, de modo que no incluye el propio aunque otra
	 * solicitud simultánea lo haya quitado primero.
	 *
	 * @return el resultado, o vacío si la publicación no existe o no es visible para el usuario
	 */
	Mono<ResultadoMeGusta> quitarMeGusta(UUID publicacion, UUID actor) {
		return baseDeDatos.sql("""
				with %s, borrado as (
				  delete from public.me_gusta mg using visible v
				   where mg.publicacion_id = v.id and mg.usuario_id = :actor
				  returning mg.publicacion_id
				)
				select (select count(*) from borrado) as cambios,
				       (select count(*) from public.me_gusta
				         where publicacion_id = :id and usuario_id <> :actor) as me_gusta,
				%s""".formatted(VISIBLE, RESUMEN_PUBLICACION))
				.bind("id", publicacion)
				.bind("actor", actor)
				.map(SocialRepository::aResultadoMeGusta)
				.one()
				.filter(resultado -> resultado.visible())
				.map(ResultadoFila::resultado);
	}

	/**
	 * Comentarios de una publicación visible para {@code actor}, del más antiguo al más nuevo y
	 * desde la posición del cursor. Si la publicación no es visible, la consulta no devuelve filas.
	 */
	Flux<FilaComentario> comentarios(UUID publicacion, UUID actor, Cursor cursor, int cantidad) {
		String sql = """
				select c.id, c.autor_id, pe.usuario as autor_usuario, pe.avatar_url as autor_avatar,
				       c.texto, c.creado
				  from public.comentarios c
				  join public.perfiles pe on pe.id = c.autor_id
				 where c.publicacion_id = :id
				   and exists (select 1 from public.publicaciones p
				                where p.id = c.publicacion_id and (not p.privada or p.autor_id = :actor))
				""" + (cursor == null ? ""
				: " and (c.creado, c.id) > (cast(:fecha as timestamptz), cast(:cursor as uuid))")
				+ " order by c.creado asc, c.id asc limit :cantidad";
		DatabaseClient.GenericExecuteSpec consulta = baseDeDatos.sql(sql)
				.bind("id", publicacion)
				.bind("actor", actor)
				.bind("cantidad", cantidad);
		if (cursor != null) {
			consulta = consulta
					.bind("fecha", cursor.fecha().atOffset(ZoneOffset.UTC))
					.bind("cursor", cursor.id());
		}
		return consulta.map(SocialRepository::aFilaComentario).all();
	}

	/** Indica si la publicación existe y {@code actor} puede verla. */
	Mono<Boolean> existeVisible(UUID publicacion, UUID actor) {
		return baseDeDatos.sql("""
				select exists (select 1 from public.publicaciones p
				                where p.id = :id and (not p.privada or p.autor_id = :actor))
				""")
				.bind("id", publicacion)
				.bind("actor", actor)
				.map(fila -> Boolean.TRUE.equals(fila.get(0, Boolean.class)))
				.one();
	}

	/**
	 * Agrega un comentario del usuario a una publicación visible para él y devuelve en la misma
	 * sentencia el comentario con su autor y el total de comentarios resultante.
	 *
	 * @return vacío si la publicación no existe, no es visible o se eliminó durante la operación
	 */
	Mono<ResultadoComentario> comentar(UUID publicacion, UUID actor, String texto) {
		return baseDeDatos.sql("""
				with %s, nuevo as (
				  insert into public.comentarios (publicacion_id, autor_id, texto)
				  select v.id, :actor, :texto from visible v
				  returning id, publicacion_id, autor_id, texto, creado
				)
				select n.id, n.autor_id, pe.usuario as autor_usuario, pe.avatar_url as autor_avatar,
				       n.texto, n.creado, n.publicacion_id,
				       (select v.autor_id from visible v) as autor_publicacion,
				       (select v.privada from visible v) as privada
				  from nuevo n
				  join public.perfiles pe on pe.id = n.autor_id
				""".formatted(VISIBLE))
				.bind("id", publicacion)
				.bind("actor", actor)
				.bind("texto", texto)
				.map(fila -> new ResultadoComentario(aFilaComentario(fila), fila.get("publicacion_id", UUID.class),
						fila.get("autor_publicacion", UUID.class),
						Boolean.TRUE.equals(fila.get("privada", Boolean.class))))
				.one();
	}

	/**
	 * Total de comentarios de la publicación. Se consulta en una sentencia aparte, después de
	 * confirmar el cambio, para que incluya los cambios ya confirmados de solicitudes simultáneas.
	 */
	Mono<Long> contarComentarios(UUID publicacion) {
		return baseDeDatos.sql("select count(*) from public.comentarios where publicacion_id = :id")
				.bind("id", publicacion)
				.map(fila -> numero(fila.get(0, Long.class)))
				.one();
	}

	/**
	 * Elimina un comentario si el usuario es su autor o el autor de la publicación, y la publicación
	 * es visible para él. La misma sentencia informa si el comentario era visible, si el usuario
	 * estaba autorizado y si la fila se eliminó, para distinguir 404, 403 y 204 sin lecturas
	 * previas.
	 *
	 * @return siempre un resultado; {@code visible} es {@code false} si no existe o no es visible
	 */
	Mono<ResultadoEliminarComentario> eliminarComentario(UUID comentario, UUID actor) {
		return baseDeDatos.sql("""
				with objetivo as (
				  select c.id, c.publicacion_id, c.autor_id, p.autor_id as autor_publicacion, p.privada
				    from public.comentarios c
				    join public.publicaciones p on p.id = c.publicacion_id
				   where c.id = :id and (not p.privada or p.autor_id = :actor)
				), borrado as (
				  delete from public.comentarios c using objetivo o
				   where c.id = o.id and (o.autor_id = :actor or o.autor_publicacion = :actor)
				  returning c.publicacion_id
				)
				select (select count(*) from objetivo) as visibles,
				       (select count(*) from objetivo o
				         where o.autor_id = :actor or o.autor_publicacion = :actor) as autorizados,
				       (select count(*) from borrado) as eliminados,
				       (select o.publicacion_id from objetivo o) as publicacion_id,
				       (select o.autor_publicacion from objetivo o) as autor_publicacion,
				       (select o.privada from objetivo o) as privada
				""")
				.bind("id", comentario)
				.bind("actor", actor)
				.map(fila -> new ResultadoEliminarComentario(numero(fila.get("visibles", Long.class)) > 0,
						numero(fila.get("autorizados", Long.class)) > 0,
						numero(fila.get("eliminados", Long.class)) > 0, fila.get("publicacion_id", UUID.class),
						fila.get("autor_publicacion", UUID.class),
						Boolean.TRUE.equals(fila.get("privada", Boolean.class))))
				.one();
	}

	/** Fila de {@code darMeGusta} y {@code quitarMeGusta} con el indicador de visibilidad. */
	private record ResultadoFila(boolean visible, ResultadoMeGusta resultado) {
	}

	private static ResultadoFila aResultadoMeGusta(Readable fila) {
		return new ResultadoFila(numero(fila.get("visibles", Long.class)) > 0,
				new ResultadoMeGusta(numero(fila.get("cambios", Long.class)) > 0, numero(fila.get("me_gusta", Long.class)),
						fila.get("autor_publicacion", UUID.class),
						Boolean.TRUE.equals(fila.get("privada", Boolean.class))));
	}

	private static FilaComentario aFilaComentario(Readable fila) {
		return new FilaComentario(fila.get("id", UUID.class), fila.get("autor_id", UUID.class),
				fila.get("autor_usuario", String.class), fila.get("autor_avatar", String.class),
				fila.get("texto", String.class), fila.get("creado", OffsetDateTime.class).toInstant());
	}

	private static long numero(Long valor) {
		return valor == null ? 0 : valor;
	}
}
