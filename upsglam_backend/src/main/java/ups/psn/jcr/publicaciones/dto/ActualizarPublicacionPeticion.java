package ups.psn.jcr.publicaciones.dto;

/** Cuerpo de {@code PATCH /publicaciones/{id}}. Ambos campos son opcionales; al menos uno debe enviarse. */
public record ActualizarPublicacionPeticion(String texto, Boolean privada) {
}
