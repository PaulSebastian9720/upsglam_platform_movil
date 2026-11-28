package ups.psn.jcr.perfiles;

import java.util.UUID;

/** Fila de perfil con sus contadores, tal como la devuelve la consulta del repositorio. */
record FilaPerfil(
		UUID id,
		String usuario,
		String nombre,
		String correo,
		String descripcion,
		String avatarUrl,
		long publicaciones,
		long meGusta,
		long seguidores,
		boolean loSigo) {
}
