package ups.psn.jcr.procesamientos;

import java.util.List;
import java.util.UUID;

/**
 * Datos que se guardan cuando un procesamiento termina con éxito: el paso a {@code lista} y las
 * métricas del servicio de GPU con sus kernels.
 *
 * @param parametros      parámetros aplicados, ya en JSON
 * @param tiemposServicio desglose de tiempos del servicio, ya en JSON
 */
public record RegistroExito(
		UUID id,
		UUID usuario,
		String gpuSolicitudId,
		String parametros,
		int ancho,
		int alto,
		String resultadoClave,
		long hilosLanzados,
		double msKernel,
		double msCpuGpu,
		double msGpuCpu,
		double msTotalServicio,
		String tiemposServicio,
		List<Kernel> kernels) {

	public RegistroExito {
		kernels = List.copyOf(kernels);
	}

	/** Un lanzamiento de kernel; {@code orden} es su posición a partir de 1. */
	public record Kernel(int orden, String kernel, int bloqueX, int bloqueY, int gridX, int gridY, long hilos,
			double ms) {
	}
}
