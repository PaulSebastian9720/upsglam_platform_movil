package ups.psn.jcr.comun;

import java.util.UUID;
import java.util.regex.Pattern;

import org.springframework.http.HttpStatus;

/** Conversión de los identificadores que llegan en la ruta. */
public final class Identificadores {

	private static final Pattern FORMATO_UUID = Pattern
			.compile("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}");

	private Identificadores() {
	}

	/**
	 * Convierte el identificador de un recurso de la ruta. Un texto que no es un UUID no puede
	 * corresponder a ningún recurso, por lo que se trata como inexistente.
	 *
	 * @throws ErrorApi 404 {@code no_encontrado} si el texto no es un UUID
	 */
	public static UUID recurso(String texto) {
		if (texto == null || !FORMATO_UUID.matcher(texto).matches()) {
			throw new ErrorApi(HttpStatus.NOT_FOUND, "no_encontrado", "El recurso no existe");
		}
		return UUID.fromString(texto);
	}
}
