package ups.psn.jcr.procesamientos;

import java.math.BigDecimal;
import java.util.List;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Catálogo de filtros y parámetros, declarado como configuración ({@code upsglam.filtros}). Es
 * igual al del servicio de GPU y permite validar una solicitud sin consultarlo.
 *
 * @param catalogo filtros admitidos, en el orden en que se publican
 */
@ConfigurationProperties(prefix = "upsglam.filtros")
public record FiltrosPropiedades(List<Filtro> catalogo) {

	public FiltrosPropiedades {
		catalogo = catalogo == null ? List.of() : List.copyOf(catalogo);
	}

	/** Un filtro y los parámetros que utiliza. */
	public record Filtro(String filtro, List<Parametro> parametros) {

		public Filtro {
			parametros = parametros == null ? List.of() : List.copyOf(parametros);
		}
	}

	/**
	 * Un parámetro de un filtro.
	 *
	 * @param nombre  nombre de la parte del formulario
	 * @param tipo    {@code opcion} (uno de {@code valores}) o {@code numero} (entre {@code minimo} y
	 *                {@code maximo}, ambos incluidos)
	 * @param valores valores admitidos de un parámetro de tipo {@code opcion}
	 * @param minimo  límite inferior de un parámetro de tipo {@code numero}
	 * @param maximo  límite superior de un parámetro de tipo {@code numero}
	 * @param defecto valor que aplica el servicio cuando se omite, escrito como texto
	 */
	public record Parametro(String nombre, String tipo, List<String> valores, BigDecimal minimo, BigDecimal maximo,
			String defecto) {

		public static final String OPCION = "opcion";
		public static final String NUMERO = "numero";

		public Parametro {
			valores = valores == null ? List.of() : List.copyOf(valores);
		}
	}
}
