package ups.psn.jcr.config;

import java.time.Duration;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Datos de conexión con el servicio de GPU.
 *
 * @param url            dirección base del servicio (en Docker Compose, {@code http://gpu:8000})
 * @param tiempoConexion tiempo máximo para abrir la conexión
 * @param tiempoSalud    tiempo máximo para la consulta de salud, de la conexión a la respuesta
 */
@ConfigurationProperties(prefix = "upsglam.gpu")
public record GpuPropiedades(String url, Duration tiempoConexion, Duration tiempoSalud) {
}
