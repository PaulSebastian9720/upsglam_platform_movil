package ups.psn.jcr.perfiles.dto;

/** Respuesta de {@code GET /usuarios/disponible}. */
public record DisponibleRespuesta(String usuario, boolean disponible) {
}
