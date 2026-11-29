package ups.psn.jcr.procesamientos;

import java.math.BigDecimal;
import java.util.LinkedHashMap;
import java.util.Map;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.procesamientos.FiltrosPropiedades.Filtro;
import ups.psn.jcr.procesamientos.FiltrosPropiedades.Parametro;

/**
 * Valida un filtro y sus parámetros con el catálogo, sin consultar al servicio de GPU. Solo se
 * examinan los parámetros que el filtro utiliza: los demás se ignoran aunque tengan un valor, igual
 * que hace el servicio con los campos sobrantes del formulario.
 */
@Component
public class ValidadorFiltros {

	/** Un número con más caracteres que estos no puede ser un valor razonable de ningún parámetro. */
	private static final int LONGITUD_MAXIMA_NUMERO = 32;

	private final CatalogoFiltros catalogo;

	public ValidadorFiltros(CatalogoFiltros catalogo) {
		this.catalogo = catalogo;
	}

	/**
	 * @param filtro     nombre del filtro recibido
	 * @param parametros partes opcionales recibidas por nombre ({@code nivel}, {@code intensidad},
	 *                   {@code direccion}); un valor {@code null} significa que se omitió
	 * @throws ErrorApi 400 {@code cuerpo_invalido} si no se indicó el filtro; 422
	 *                  {@code parametro_invalido} con el {@code campo} correspondiente si el filtro no
	 *                  existe o un parámetro tiene una opción inexistente, un número fuera de rango o
	 *                  un tipo equivocado
	 */
	public SolicitudFiltro validar(String filtro, Map<String, String> parametros) {
		if (filtro == null) {
			throw new ErrorApi(HttpStatus.BAD_REQUEST, "cuerpo_invalido", "Falta la parte «filtro»", "filtro");
		}
		Filtro definicion = catalogo.buscar(filtro)
				.orElseThrow(() -> invalido("filtro", "El filtro no existe"));
		Map<String, String> validados = new LinkedHashMap<>();
		for (Parametro parametro : definicion.parametros()) {
			String valor = parametros.get(parametro.nombre());
			if (valor != null) {
				validados.put(parametro.nombre(), normalizar(parametro, valor));
			}
		}
		return new SolicitudFiltro(definicion.filtro(), validados);
	}

	/**
	 * Parámetros que se aplican a un filtro con los valores indicados: los del filtro, cada uno con
	 * el valor dado o, si falta, el valor por defecto, en forma canónica (los números sin ceros
	 * sobrantes, de modo que {@code 1} y {@code 1.0}, o {@code 1.50} y {@code 1.5}, coinciden). Lo
	 * que el filtro no utiliza se descarta. Sirve para comparar lo pedido con lo que se aplicó, que
	 * incluye los valores por defecto, sin consultar al servicio de GPU.
	 *
	 * @param valores valores pedidos o aplicados, por nombre; los números pueden ser números o texto
	 * @return los parámetros del filtro por nombre; vacío si el filtro no existe
	 */
	public Map<String, String> aplicados(String filtro, Map<String, ?> valores) {
		Map<String, String> aplicados = new LinkedHashMap<>();
		catalogo.buscar(filtro).ifPresent(definicion -> {
			for (Parametro parametro : definicion.parametros()) {
				Object valor = valores.get(parametro.nombre());
				String texto = valor == null ? parametro.defecto() : String.valueOf(valor);
				aplicados.put(parametro.nombre(), canonico(parametro, texto));
			}
		});
		return aplicados;
	}

	private static String canonico(Parametro parametro, String texto) {
		if (Parametro.OPCION.equals(parametro.tipo())) {
			return texto;
		}
		try {
			return new BigDecimal(texto.trim()).stripTrailingZeros().toPlainString();
		} catch (NumberFormatException e) {
			return texto;
		}
	}

	private static String normalizar(Parametro parametro, String valor) {
		if (Parametro.OPCION.equals(parametro.tipo())) {
			if (!parametro.valores().contains(valor)) {
				throw invalido(parametro.nombre(),
						"«" + parametro.nombre() + "» admite " + String.join(", ", parametro.valores()));
			}
			return valor;
		}
		BigDecimal numero = leerNumero(parametro, valor);
		if (numero.compareTo(parametro.minimo()) < 0 || numero.compareTo(parametro.maximo()) > 0) {
			throw invalido(parametro.nombre(), "«" + parametro.nombre() + "» debe estar entre "
					+ parametro.minimo().toPlainString() + " y " + parametro.maximo().toPlainString());
		}
		return numero.stripTrailingZeros().toPlainString();
	}

	private static BigDecimal leerNumero(Parametro parametro, String valor) {
		String texto = valor.trim();
		try {
			if (texto.isEmpty() || texto.length() > LONGITUD_MAXIMA_NUMERO) {
				throw new NumberFormatException();
			}
			return new BigDecimal(texto);
		} catch (NumberFormatException e) {
			throw invalido(parametro.nombre(), "«" + parametro.nombre() + "» debe ser un número");
		}
	}

	private static ErrorApi invalido(String campo, String detalle) {
		return new ErrorApi(HttpStatus.UNPROCESSABLE_CONTENT, "parametro_invalido", detalle, campo);
	}
}
