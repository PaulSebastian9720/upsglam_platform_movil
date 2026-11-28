package ups.psn.jcr.config;

import java.time.Duration;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.util.unit.DataSize;

/**
 * Datos de conexión con el servicio de GPU.
 *
 * @param url                   dirección base del servicio (en Docker Compose, {@code http://gpu:8000})
 * @param tiempoConexion        tiempo máximo para abrir la conexión
 * @param tiempoSalud           tiempo máximo para la consulta de salud, de la conexión a la respuesta
 * @param tiempoProcesar        tiempo máximo de {@code POST /api/procesar}, del envío de la imagen a la respuesta;
 *                              incluye la espera en la cola del servicio
 * @param tiempoDescarga        tiempo máximo de {@code GET /api/resultados/{id}}
 * @param tiempoInactividad     tiempo máximo que una conexión puede permanecer sin uso antes de cerrarse; debe
 *                              ser menor que el tiempo que el servicio mantiene abierta una conexión inactiva
 *                              (5 s, el predeterminado de uvicorn), para no reutilizar una conexión que el
 *                              servicio ya cerró
 * @param tamanoMaximoResultado tamaño máximo de una respuesta del servicio que se lee en memoria; es el de
 *                              la imagen más grande que admite el bucket de resultados
 */
@ConfigurationProperties(prefix = "upsglam.gpu")
public record GpuPropiedades(String url, Duration tiempoConexion, Duration tiempoSalud, Duration tiempoProcesar,
		Duration tiempoDescarga, Duration tiempoInactividad, DataSize tamanoMaximoResultado) {
}
