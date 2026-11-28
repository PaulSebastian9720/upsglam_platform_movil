package ups.psn.jcr.comun;

import org.springframework.http.HttpStatus;

/**
 * Reglas comunes de las listas paginadas por cursor ({@code docs/backend/api.md}, sección 2). Los
 * controladores pasan los parámetros de consulta como texto, de modo que cualquier valor
 * inválido produce 422 {@code campo_invalido} y no un error genérico de conversión.
 */
public final class Paginacion {

	public static final int LIMITE_MINIMO = 1;
	public static final int LIMITE_MAXIMO = 50;
	public static final String CAMPO_LIMITE = "limite";

	private Paginacion() {
	}

	/**
	 * Resuelve el límite de elementos por página.
	 *
	 * @param solicitado valor del parámetro {@code limite}, o {@code null} si se omitió
	 * @param porDefecto límite de la lista cuando no se envía el parámetro
	 * @throws ErrorApi 422 {@code campo_invalido} si no es un entero entre 1 y 50
	 */
	public static int limite(String solicitado, int porDefecto) {
		if (solicitado == null || solicitado.isBlank()) {
			return porDefecto;
		}
		int valor;
		try {
			valor = Integer.parseInt(solicitado.trim());
		}
		catch (NumberFormatException e) {
			throw limiteInvalido();
		}
		if (valor < LIMITE_MINIMO || valor > LIMITE_MAXIMO) {
			throw limiteInvalido();
		}
		return valor;
	}

	/**
	 * Decodifica el parámetro {@code cursor}. La primera página se pide sin cursor, y entonces
	 * devuelve {@code null}.
	 *
	 * @throws ErrorApi 422 {@code campo_invalido} si el cursor no puede decodificarse
	 */
	public static Cursor cursor(String solicitado) {
		return solicitado == null || solicitado.isEmpty() ? null : Cursor.decodificar(solicitado);
	}

	private static ErrorApi limiteInvalido() {
		return new ErrorApi(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido",
				"El límite debe ser un entero entre " + LIMITE_MINIMO + " y " + LIMITE_MAXIMO, CAMPO_LIMITE);
	}
}
