package ups.psn.jcr.eventos.dto;

import ups.psn.jcr.social.dto.ComentarioRespuesta;

/** Datos del evento {@code comentario_nuevo}. */
public record ComentarioNuevoEvento(String publicacionId, long comentarios, ComentarioRespuesta comentario) {
}
