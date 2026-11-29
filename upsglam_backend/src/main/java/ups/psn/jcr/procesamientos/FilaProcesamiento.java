package ups.psn.jcr.procesamientos;

import java.time.Instant;
import java.util.UUID;

/**
 * Fila del historial tal como se guarda; {@code parametros} es el JSON de la columna y
 * {@code publicacionId} es la publicación creada a partir del procesamiento, o {@code null} si no
 * está publicado.
 */
record FilaProcesamiento(UUID id, String filtro, String parametros, String estado, String originalClave,
		String resultadoClave, String errorCodigo, Instant creado, UUID publicacionId) {
}
