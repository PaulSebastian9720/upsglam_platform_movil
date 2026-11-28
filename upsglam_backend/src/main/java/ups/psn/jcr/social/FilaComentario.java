package ups.psn.jcr.social;

import java.time.Instant;
import java.util.UUID;

/** Comentario con su autor, tal como lo devuelve la consulta del repositorio. */
record FilaComentario(UUID id, UUID autorId, String autorUsuario, String autorAvatarUrl, String texto,
		Instant creado) {
}
