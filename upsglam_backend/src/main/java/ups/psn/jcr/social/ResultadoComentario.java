package ups.psn.jcr.social;

import java.util.UUID;

/**
 * Comentario recién creado con los datos de su publicación, obtenidos en la misma sentencia.
 */
record ResultadoComentario(FilaComentario comentario, UUID publicacionId, UUID autorPublicacion, boolean privada) {
}
