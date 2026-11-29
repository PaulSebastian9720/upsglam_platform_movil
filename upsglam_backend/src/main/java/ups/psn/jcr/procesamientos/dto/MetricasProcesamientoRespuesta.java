package ups.psn.jcr.procesamientos.dto;

import java.util.List;
import java.util.Map;

/**
 * Ficha técnica de GPU de un procesamiento dentro de {@code GET /procesamientos/{id}/foto}. Tiene
 * los mismos campos que {@link MetricasRespuesta} sin los que ya trae el procesamiento. Si el
 * procesamiento falló antes de lanzar kernels no existen métricas: los campos numéricos son
 * {@code null} y {@code kernels} está vacío. {@code gpuSolicitudId} puede existir aun así, cuando
 * el servicio de GPU respondió con un error.
 */
public record MetricasProcesamientoRespuesta(
		String gpuSolicitudId,
		Integer ancho,
		Integer alto,
		Long hilosLanzados,
		Double msKernel,
		Double msCpuGpu,
		Double msGpuCpu,
		Double msTotalServicio,
		Double msTotalApi,
		Map<String, Object> tiemposServicio,
		List<KernelRespuesta> kernels) {
}
