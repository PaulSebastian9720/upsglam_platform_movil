package ups.psn.jcr.social;

import java.util.UUID;

/**
 * Resultado de dar o quitar un me gusta, calculado en la misma sentencia que lo modifica.
 *
 * @param cambio si la sentencia agregó o eliminó una fila; es {@code false} cuando el me gusta ya
 *        estaba en el estado pedido
 * @param meGusta total de me gusta de la publicación después de la operación
 * @param autorPublicacion autor de la publicación
 * @param privada si la publicación es privada
 */
record ResultadoMeGusta(boolean cambio, long meGusta, UUID autorPublicacion, boolean privada) {
}
