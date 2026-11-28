package ups.psn.jcr.comun;

import java.util.Optional;

import org.springframework.http.MediaType;

/**
 * Formatos de imagen que admite la API. El formato se determina por los bytes iniciales del
 * contenido y nunca por la extensión ni por el tipo que declara el cliente.
 */
public enum FormatoImagen {

	JPEG(MediaType.IMAGE_JPEG, "jpg"),
	PNG(MediaType.IMAGE_PNG, "png"),
	WEBP(MediaType.parseMediaType("image/webp"), "webp");

	private final MediaType tipo;
	private final String extension;

	FormatoImagen(MediaType tipo, String extension) {
		this.tipo = tipo;
		this.extension = extension;
	}

	public MediaType tipo() {
		return tipo;
	}

	/** Extensión del archivo guardado, sin el punto. */
	public String extension() {
		return extension;
	}

	/** Identifica el formato por la firma del archivo; vacío si no es JPEG, PNG ni WEBP. */
	public static Optional<FormatoImagen> detectar(byte[] contenido) {
		if (contenido == null) {
			return Optional.empty();
		}
		if (empiezaCon(contenido, 0, 0xFF, 0xD8, 0xFF)) {
			return Optional.of(JPEG);
		}
		if (empiezaCon(contenido, 0, 0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A)) {
			return Optional.of(PNG);
		}
		if (empiezaCon(contenido, 0, 'R', 'I', 'F', 'F') && empiezaCon(contenido, 8, 'W', 'E', 'B', 'P')) {
			return Optional.of(WEBP);
		}
		return Optional.empty();
	}

	private static boolean empiezaCon(byte[] contenido, int desde, int... firma) {
		if (contenido.length < desde + firma.length) {
			return false;
		}
		for (int i = 0; i < firma.length; i++) {
			if ((contenido[desde + i] & 0xFF) != firma[i]) {
				return false;
			}
		}
		return true;
	}
}
