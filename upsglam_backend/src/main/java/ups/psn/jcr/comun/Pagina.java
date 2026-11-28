package ups.psn.jcr.comun;

import java.util.List;
import java.util.function.Function;

/**
 * Respuesta de toda lista paginada por cursor. El repositorio consulta un elemento más que el
 * límite para saber si quedan más sin una segunda consulta.
 */
public record Pagina<T>(List<T> elementos, String siguienteCursor, boolean hayMas) {

	/**
	 * @param consultados filas obtenidas, como máximo {@code limite + 1}, ya ordenadas
	 * @param limite elementos que se entregan en la página
	 * @param cursorDe posición de un elemento, para formar el cursor del último entregado
	 */
	public static <T> Pagina<T> de(List<T> consultados, int limite, Function<T, Cursor> cursorDe) {
		boolean hayMas = consultados.size() > limite;
		List<T> elementos = hayMas ? List.copyOf(consultados.subList(0, limite)) : List.copyOf(consultados);
		String siguiente = hayMas ? cursorDe.apply(elementos.get(elementos.size() - 1)).codificar() : null;
		return new Pagina<>(elementos, siguiente, hayMas);
	}
}
