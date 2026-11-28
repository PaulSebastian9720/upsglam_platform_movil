package ups.psn.jcr.procesamientos;

import java.util.UUID;

/**
 * Procesamiento unido a sus métricas. Los campos de métrica son {@code null} si no existen
 * ({@code tiemposServicio} es el JSON de la columna).
 */
record FilaMetricas(UUID id, String gpuSolicitudId, String filtro, String estado, Integer ancho, Integer alto,
		Long hilosLanzados, Double msKernel, Double msCpuGpu, Double msGpuCpu, Double msTotalServicio,
		Double msTotalApi, String tiemposServicio) {
}
