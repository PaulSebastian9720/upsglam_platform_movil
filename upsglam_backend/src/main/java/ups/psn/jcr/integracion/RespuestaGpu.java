package ups.psn.jcr.integracion;

import java.util.List;
import java.util.Map;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import com.fasterxml.jackson.annotation.JsonProperty;

/**
 * Respuesta 200 de {@code POST /api/procesar} del servicio de GPU (servicio-gpu/api.md §1.1). Los
 * nombres de campo son los del servicio; esta clase no se devuelve a la aplicación.
 *
 * @param id           identificador de la solicitud en el servicio; sirve para descargar el resultado
 * @param parametros   valores que el servicio aplicó, incluidos los valores por defecto
 * @param tiemposMs    tiempos del servicio por etapa, en milisegundos
 * @param urlResultado ruta relativa del resultado en el servicio
 */
@JsonIgnoreProperties(ignoreUnknown = true)
public record RespuestaGpu(String id, String estado, String filtro, Map<String, Object> parametros, int ancho,
		int alto, Metricas metricas, @JsonProperty("tiempos_ms") Map<String, Double> tiemposMs,
		@JsonProperty("url_resultado") String urlResultado) {

	/** Métricas de la solicitud; con varios kernels, {@code hilosLanzados} y {@code msKernel} son la suma. */
	@JsonIgnoreProperties(ignoreUnknown = true)
	public record Metricas(List<Integer> bloque, List<Integer> grid,
			@JsonProperty("hilos_lanzados") long hilosLanzados, @JsonProperty("ms_kernel") double msKernel,
			@JsonProperty("ms_cpu_gpu") double msCpuGpu, @JsonProperty("ms_gpu_cpu") double msGpuCpu,
			List<Kernel> kernels) {
	}

	/** Un lanzamiento de kernel. */
	@JsonIgnoreProperties(ignoreUnknown = true)
	public record Kernel(String kernel, List<Integer> bloque, List<Integer> grid, long hilos, double ms) {
	}
}
