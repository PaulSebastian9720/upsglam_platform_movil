package ups.psn.jcr.procesamientos.dto;

import java.time.Instant;
import java.util.Map;

/**
 * Esquema del procesamiento de la API (api.md §6.2). Las URL son firmadas y vigentes una hora; las
 * claves son la ruta estable de cada archivo.
 *
 * @param parametros valores que aplicó el servicio de GPU, incluidos los valores por defecto
 * @param creado     instante de creación, en UTC y con precisión de segundos
 */
public record ProcesamientoRespuesta(
		String id,
		String filtro,
		Map<String, Object> parametros,
		String estado,
		String originalUrl,
		String originalClave,
		String resultadoUrl,
		String resultadoClave,
		Instant creado) {
}
