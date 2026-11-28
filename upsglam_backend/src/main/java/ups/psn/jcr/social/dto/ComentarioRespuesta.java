package ups.psn.jcr.social.dto;

import java.time.Instant;

import ups.psn.jcr.publicaciones.dto.AutorRespuesta;

/**
 * Esquema {@code comentario} de la regla 08 del frontend (api.md §8).
 *
 * @param creado instante de creación, en UTC y con precisión de segundos
 */
public record ComentarioRespuesta(String id, AutorRespuesta autor, String texto, Instant creado) {
}
