package ups.psn.jcr.perfiles.dto;

import com.fasterxml.jackson.annotation.JsonInclude;

/**
 * Esquema {@code perfil} de la regla 08 del frontend. {@code correo} solo se incluye en el
 * perfil propio; en los demás se omite del JSON.
 */
public record PerfilRespuesta(
		String id,
		String usuario,
		String nombre,
		@JsonInclude(JsonInclude.Include.NON_NULL) String correo,
		String descripcion,
		String avatarUrl,
		long publicaciones,
		long meGusta,
		long seguidores,
		boolean loSigo) {

	public PerfilRespuesta sinCorreo() {
		return new PerfilRespuesta(id, usuario, nombre, null, descripcion, avatarUrl, publicaciones, meGusta,
				seguidores, loSigo);
	}
}
