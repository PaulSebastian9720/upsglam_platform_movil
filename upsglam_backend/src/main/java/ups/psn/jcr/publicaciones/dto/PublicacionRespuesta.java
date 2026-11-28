package ups.psn.jcr.publicaciones.dto;

import java.time.Instant;

/**
 * Esquema {@code publicacion} de la regla 08 del frontend (api.md §7). {@code imagenUrl} es una URL
 * firmada vigente una hora; {@code imagenClave} es la ruta estable del archivo.
 *
 * @param creada instante de creación, en UTC y con precisión de segundos
 */
public record PublicacionRespuesta(
		String id,
		AutorRespuesta autor,
		String imagenUrl,
		String imagenClave,
		String filtro,
		String texto,
		long meGusta,
		boolean meGustaMio,
		long comentarios,
		boolean privada,
		Instant creada) {
}
