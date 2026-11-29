package ups.psn.jcr.procesamientos.dto;

import java.time.Instant;
import java.util.Map;

import com.fasterxml.jackson.annotation.JsonInclude;

/**
 * Un procesamiento dentro de una foto agrupada. A diferencia de {@link ProcesamientoRespuesta} no
 * repite el original, que es el de la foto.
 *
 * @param resultadoUrl  URL firmada del resultado; es {@code null}, igual que {@code resultadoClave}, salvo en
 *                      estado {@code lista}
 * @param publicacionId publicación creada a partir del procesamiento, o {@code null} si no está publicado
 * @param error         código del error de un procesamiento en {@code fallo}; en los demás estados no aparece
 * @param metricas      ficha técnica de GPU; solo aparece en {@code GET /procesamientos/{id}/foto}
 */
public record ProcesamientoDeFotoRespuesta(
		String id,
		String filtro,
		Map<String, Object> parametros,
		String estado,
		String resultadoUrl,
		String resultadoClave,
		String publicacionId,
		Instant creado,
		@JsonInclude(JsonInclude.Include.NON_NULL) String error,
		@JsonInclude(JsonInclude.Include.NON_NULL) MetricasProcesamientoRespuesta metricas) {
}
