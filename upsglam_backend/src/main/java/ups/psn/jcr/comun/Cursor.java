package ups.psn.jcr.comun;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.format.DateTimeParseException;
import java.util.Base64;
import java.util.UUID;
import java.util.regex.Pattern;

import org.springframework.http.HttpStatus;

/**
 * Posición de una lista paginada por cursor: la fecha y el id del último elemento entregado. Se
 * codifica como {@code fecha|id} en Base64 URL sin relleno, y para la aplicación es un texto
 * opaco. Un cursor que no puede decodificarse produce 422 {@code campo_invalido} sobre el campo
 * {@code cursor}.
 */
public record Cursor(Instant fecha, UUID id) {

	public static final String CAMPO = "cursor";

	private static final char SEPARADOR = '|';
	private static final Pattern FORMATO_UUID = Pattern
			.compile("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}");

	public Cursor {
		if (fecha == null || id == null) {
			throw new IllegalArgumentException("El cursor requiere fecha e id");
		}
	}

	public String codificar() {
		String texto = fecha.toString() + SEPARADOR + id;
		return Base64.getUrlEncoder().withoutPadding().encodeToString(texto.getBytes(StandardCharsets.UTF_8));
	}

	/**
	 * Decodifica un cursor recibido de la aplicación.
	 *
	 * @throws ErrorApi 422 {@code campo_invalido} si el texto no es un cursor válido
	 */
	public static Cursor decodificar(String texto) {
		if (texto == null || texto.isBlank()) {
			throw invalido();
		}
		try {
			byte[] bytes = Base64.getUrlDecoder().decode(texto);
			String plano = new String(bytes, StandardCharsets.UTF_8);
			int corte = plano.indexOf(SEPARADOR);
			if (corte < 1 || corte != plano.lastIndexOf(SEPARADOR)) {
				throw invalido();
			}
			String textoId = plano.substring(corte + 1);
			if (!FORMATO_UUID.matcher(textoId).matches()) {
				throw invalido();
			}
			return new Cursor(Instant.parse(plano.substring(0, corte)), UUID.fromString(textoId));
		}
		catch (IllegalArgumentException | DateTimeParseException e) {
			throw invalido();
		}
	}

	private static ErrorApi invalido() {
		return new ErrorApi(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "El cursor no es válido", CAMPO);
	}
}
