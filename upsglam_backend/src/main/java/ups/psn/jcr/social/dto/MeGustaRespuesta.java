package ups.psn.jcr.social.dto;

/**
 * Respuesta de {@code PUT} y {@code DELETE /publicaciones/{id}/me-gusta}: el total de me gusta de la
 * publicación tras la operación y si el usuario del token le dio me gusta.
 */
public record MeGustaRespuesta(String publicacionId, long meGusta, boolean meGustaMio) {
}
