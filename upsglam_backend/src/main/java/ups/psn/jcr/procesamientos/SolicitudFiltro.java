package ups.psn.jcr.procesamientos;

import java.util.Map;

/**
 * Filtro y parámetros ya validados, listos para enviarse al servicio de GPU. {@code parametros}
 * solo contiene los que el filtro utiliza y la persona indicó, con el valor normalizado; los
 * omitidos toman el valor por defecto en el servicio.
 */
public record SolicitudFiltro(String filtro, Map<String, String> parametros) {

	public SolicitudFiltro {
		parametros = Map.copyOf(parametros);
	}
}
