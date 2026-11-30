package ups.psn.jcr.eventos.dto;

/** Datos del evento {@code publicacion_nueva}: solo identifica la publicación y a su autor. */
public record PublicacionNuevaEvento(String publicacionId, String autorId) {
}
