package ups.psn.jcr.procesamientos.dto;

import java.time.Instant;
import java.util.List;

/**
 * Una foto con los procesamientos que se le aplicaron, agrupados por su archivo original
 * (api.md §6.3.1 y §6.3.2).
 *
 * @param originalClave  ruta estable del original; identifica a la foto
 * @param originalUrl    URL firmada del original, o {@code null} si no llegó a subirse a Storage
 * @param creado         instante del procesamiento más reciente de la foto, con precisión de segundos
 * @param procesamientos del más nuevo al más antiguo; nunca está vacía
 */
public record FotoRespuesta(
		String originalClave,
		String originalUrl,
		Instant creado,
		List<ProcesamientoDeFotoRespuesta> procesamientos) {
}
