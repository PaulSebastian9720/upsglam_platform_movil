package ups.psn.jcr.procesamientos.dto;

import java.util.List;
import java.util.Map;

/**
 * Métricas de GPU de un procesamiento (api.md §6.4). Si el procesamiento falló antes de lanzar
 * kernels no existen métricas: los campos numéricos son {@code null} y {@code kernels} está vacío.
 *
 * @param gpuSolicitudId  identificador que asignó el servicio de GPU, o {@code null} si no llegó a asignarlo
 * @param ancho           ancho de la imagen en píxeles, o {@code null} si no se conoce
 * @param msTotalApi      tiempo de punta a punta en el backend
 * @param tiemposServicio desglose del servicio (decodificación, cola, gpu, codificación y total)
 */
public record MetricasRespuesta(
		String procesamientoId,
		String gpuSolicitudId,
		String filtro,
		String estado,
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
