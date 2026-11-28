package ups.psn.jcr.publicaciones;

import java.util.UUID;

/**
 * Resultado de intentar publicar un procesamiento propio: si ya tenía una publicación y, si se
 * creó la publicación, su id. Sin id y sin publicación previa, el procesamiento no estaba en
 * {@code lista}.
 */
record ResultadoPublicar(boolean yaPublicado, UUID publicacionId) {
}
