package ups.psn.jcr.social;

import java.util.UUID;

/** Perfil de otro usuario con sus contadores, tal como lo devuelven las consultas de seguidores. */
record FilaPerfilSocial(
		UUID id,
		String usuario,
		String nombre,
		String descripcion,
		String avatarUrl,
		long publicaciones,
		long meGusta,
		long seguidores,
		boolean loSigo) {
}
