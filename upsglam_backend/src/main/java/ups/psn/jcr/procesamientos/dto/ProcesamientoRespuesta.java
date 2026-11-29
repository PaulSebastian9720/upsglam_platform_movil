package ups.psn.jcr.procesamientos.dto;

import java.time.Instant;
import java.util.Map;

import com.fasterxml.jackson.annotation.JsonInclude;

/**
 * Esquema del procesamiento de la API (api.md §6.2). Las URL son firmadas y vigentes una hora; las
 * claves son la ruta estable de cada archivo.
 *
 * @param parametros valores que aplicó el servicio de GPU, incluidos los valores por defecto
 * @param creado     instante de creación, en UTC y con precisión de segundos
 * @param publicacionId publicación creada a partir del procesamiento, o {@code null} si no está publicado
 * @param error      código del error de un procesamiento en {@code fallo}; en los demás estados el campo
 *                   no aparece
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
		Instant creado,
		String publicacionId,
		@JsonInclude(JsonInclude.Include.NON_NULL) String error) {

	/** Procesamiento sin publicar y sin error, como el que devuelve {@code POST /procesamientos}. */
	public ProcesamientoRespuesta(String id, String filtro, Map<String, Object> parametros, String estado,
			String originalUrl, String originalClave, String resultadoUrl, String resultadoClave, Instant creado) {
		this(id, filtro, parametros, estado, originalUrl, originalClave, resultadoUrl, resultadoClave, creado, null, null);
	}
}
