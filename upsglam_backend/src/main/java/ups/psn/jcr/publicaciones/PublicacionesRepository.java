package ups.psn.jcr.publicaciones;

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
 * Consultas de publicaciones. Toda lectura incluye la condición de visibilidad ({@code not privada}
 * o autor igual al usuario del token) y toda modificación incluye al autor, de modo que un
 * identificador ajeno nunca altera una fila ni revela una publicación privada.
 */
@Repository
public class PublicacionesRepository {

	private static final String SELECCION = """
			select p.id, p.autor_id, pe.usuario as autor_usuario, pe.avatar_url as autor_avatar,
			       p.imagen_clave, p.filtro, p.texto, p.privada, p.creada,
			       (select count(*) from public.me_gusta mg where mg.publicacion_id = p.id) as me_gusta,
			       exists (select 1 from public.me_gusta mg
			                where mg.publicacion_id = p.id and mg.usuario_id = :actor) as me_gusta_mio,
			       (select count(*) from public.comentarios c where c.publicacion_id = p.id) as comentarios
			  from public.publicaciones p
			  join public.perfiles pe on pe.id = p.autor_id
			""";

	private static final String ORDEN = " order by p.creada desc, p.id desc limit :cantidad";
	private static final String DESDE_CURSOR = " and (p.creada, p.id) < (cast(:fecha as timestamptz), cast(:cursor as uuid))";

	private final DatabaseClient baseDeDatos;

	public PublicacionesRepository(DatabaseClient baseDeDatos) {
		this.baseDeDatos = baseDeDatos;
	}

	/**
	 * Publica un procesamiento propio en una sola sentencia: la fila nueva solo se inserta si el
	 * procesamiento es del usuario, está en {@code lista} y no tiene publicación. La imagen de la
	 * publicación es el resultado del procesamiento; no se copia.
	 *
	 * @return si el procesamiento ya estaba publicado y el id de la publicación creada, o vacío si
	 *         el procesamiento no existe o es ajeno
	 * @throws org.springframework.dao.DuplicateKeyException si otra solicitud lo publicó entre medias
	 */
	Mono<ResultadoPublicar> publicar(UUID procesamiento, UUID autor, String texto, boolean privada) {
		return baseDeDatos.sql("""
				with candidato as (
				  select p.id, p.usuario_id, p.resultado_clave, p.filtro, p.estado,
				         exists (select 1 from public.publicaciones x where x.procesamiento_id = p.id) as publicado
				    from public.procesamientos p
				   where p.id = :procesamiento and p.usuario_id = :autor
				), nueva as (
				  insert into public.publicaciones (autor_id, procesamiento_id, imagen_clave, filtro, texto, privada)
				  select c.usuario_id, c.id, c.resultado_clave, c.filtro, :texto, :privada
				    from candidato c
				   where c.estado = 'lista' and not c.publicado
				  returning id
				)
				select c.publicado, (select n.id from nueva n) as publicacion_id
				  from candidato c
				""")
				.bind("procesamiento", procesamiento)
				.bind("autor", autor)
				.bind("texto", texto)
				.bind("privada", privada)
				.map(fila -> new ResultadoPublicar(Boolean.TRUE.equals(fila.get("publicado", Boolean.class)),
						fila.get("publicacion_id", UUID.class)))
				.one();
	}

	/** Inicio: publicaciones públicas de todos los usuarios, de la más nueva a la más antigua. */
	Flux<FilaPublicacion> inicio(UUID actor, Cursor cursor, int cantidad) {
		return pagina("not p.privada", null, actor, cursor, cantidad);
	}

	/** Publicaciones de {@code autor}; las privadas solo se incluyen si {@code actor} es el autor. */
	Flux<FilaPublicacion> deUsuario(UUID autor, UUID actor, Cursor cursor, int cantidad) {
		return pagina("p.autor_id = :autor and (not p.privada or p.autor_id = :actor)", autor, actor, cursor,
				cantidad);
	}

	private Flux<FilaPublicacion> pagina(String condicion, UUID autor, UUID actor, Cursor cursor, int cantidad) {
		String sql = SELECCION + " where " + condicion + (cursor == null ? "" : DESDE_CURSOR) + ORDEN;
		DatabaseClient.GenericExecuteSpec consulta = baseDeDatos.sql(sql)
				.bind("actor", actor)
				.bind("cantidad", cantidad);
		if (autor != null) {
			consulta = consulta.bind("autor", autor);
		}
		if (cursor != null) {
			consulta = consulta
					.bind("fecha", cursor.fecha().atOffset(ZoneOffset.UTC))
					.bind("cursor", cursor.id());
		}
		return consulta.map(PublicacionesRepository::aFila).all();
	}

	/** La publicación si existe y {@code actor} puede verla; vacío en caso contrario. */
	Mono<FilaPublicacion> buscar(UUID id, UUID actor) {
		return baseDeDatos.sql(SELECCION + " where p.id = :id and (not p.privada or p.autor_id = :actor)")
				.bind("id", id)
				.bind("actor", actor)
				.map(PublicacionesRepository::aFila)
				.one();
	}

	/** Indica si la publicación existe y {@code actor} puede verla. */
	Mono<Boolean> existeVisible(UUID id, UUID actor) {
		return baseDeDatos.sql("""
				select exists (select 1 from public.publicaciones p
				                where p.id = :id and (not p.privada or p.autor_id = :actor))
				""")
				.bind("id", id)
				.bind("actor", actor)
				.map(fila -> Boolean.TRUE.equals(fila.get(0, Boolean.class)))
				.one();
	}

	/** Indica si existe un perfil con ese identificador. */
	Mono<Boolean> existePerfil(UUID id) {
		return baseDeDatos.sql("select exists (select 1 from public.perfiles where id = :id)")
				.bind("id", id)
				.map(fila -> Boolean.TRUE.equals(fila.get(0, Boolean.class)))
				.one();
	}

	/**
	 * Cambia solo los campos recibidos de una publicación del autor. La sentencia incluye al autor,
	 * de modo que no altera una publicación ajena.
	 *
	 * @return las filas modificadas: 0 si no existe o no es del autor
	 */
	Mono<Long> actualizar(UUID id, UUID autor, String texto, Boolean privada) {
		DatabaseClient.GenericExecuteSpec consulta = baseDeDatos.sql("""
				update public.publicaciones
				   set texto = coalesce(:texto, texto), privada = coalesce(:privada, privada)
				 where id = :id and autor_id = :autor
				""")
				.bind("id", id)
				.bind("autor", autor);
		consulta = texto == null ? consulta.bindNull("texto", String.class) : consulta.bind("texto", texto);
		consulta = privada == null ? consulta.bindNull("privada", Boolean.class) : consulta.bind("privada", privada);
		return consulta.fetch().rowsUpdated();
	}

	/**
	 * Elimina la publicación del autor, con sus comentarios y me gusta en cascada, y devuelve en la
	 * misma sentencia la clave de su imagen y si el procesamiento de origen sigue existiendo (la
	 * columna {@code procesamiento_id} pasa a nula cuando se elimina del historial).
	 *
	 * @return vacío si no existe o no es del autor
	 */
	Mono<PublicacionEliminada> eliminar(UUID id, UUID autor) {
		return baseDeDatos.sql("""
				delete from public.publicaciones p
				 where p.id = :id and p.autor_id = :autor
				returning p.imagen_clave, (p.procesamiento_id is not null) as con_procesamiento
				""")
				.bind("id", id)
				.bind("autor", autor)
				.map(fila -> new PublicacionEliminada(fila.get("imagen_clave", String.class),
						Boolean.TRUE.equals(fila.get("con_procesamiento", Boolean.class))))
				.one();
	}

	private static FilaPublicacion aFila(Readable fila) {
		return new FilaPublicacion(fila.get("id", UUID.class), fila.get("autor_id", UUID.class),
				fila.get("autor_usuario", String.class), fila.get("autor_avatar", String.class),
				fila.get("imagen_clave", String.class), fila.get("filtro", String.class),
				fila.get("texto", String.class), Boolean.TRUE.equals(fila.get("privada", Boolean.class)),
				fila.get("creada", OffsetDateTime.class).toInstant(), numero(fila.get("me_gusta", Long.class)),
				Boolean.TRUE.equals(fila.get("me_gusta_mio", Boolean.class)),
				numero(fila.get("comentarios", Long.class)));
	}

	private static long numero(Long valor) {
		return valor == null ? 0 : valor;
	}
}
