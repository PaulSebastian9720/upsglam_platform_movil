package ups.psn.jcr.publicaciones.dto;

/** Autor de una publicación, con los campos del esquema {@code autor} de la regla 08 del frontend. */
public record AutorRespuesta(String id, String usuario, String avatarUrl) {
}
