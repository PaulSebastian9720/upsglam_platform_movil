package ups.psn.jcr.social;

import java.util.UUID;

/**
 * Resultado de eliminar un comentario, calculado en la misma sentencia que lo borra.
 *
 * @param visible si el comentario existe y su publicación es visible para el usuario
 * @param autorizado si el usuario es el autor del comentario o de la publicación
 * @param eliminado si esta sentencia borró la fila
 */
record ResultadoEliminarComentario(boolean visible, boolean autorizado, boolean eliminado, UUID publicacionId,
		UUID autorPublicacion, boolean privada) {
}
