package ups.psn.jcr.publicaciones.dto;

/**
 * Cuerpo de {@code POST /publicaciones}. {@code procesamientoId} es texto para que un valor que no
 * es un UUID responda 422 {@code campo_invalido} sobre ese campo.
 */
public record CrearPublicacionPeticion(String procesamientoId, String texto, Boolean privada) {
}
