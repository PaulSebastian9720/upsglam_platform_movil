package ups.psn.jcr.eventos.dto;

/** Datos del evento {@code comentario_eliminado}. */
public record ComentarioEliminadoEvento(String publicacionId, long comentarios, String comentarioId) {
}
