package ups.psn.jcr.publicaciones;

import java.time.Instant;
import java.util.UUID;

/** Publicación con su autor y sus contadores, tal como la devuelve la consulta del repositorio. */
record FilaPublicacion(UUID id, UUID autorId, String autorUsuario, String autorAvatarUrl, String imagenClave,
		String filtro, String texto, boolean privada, Instant creada, long meGusta, boolean meGustaMio,
		long comentarios) {
}
