package ups.psn.jcr.config;

import java.time.Duration;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Datos de conexión con Supabase Storage. La clave secreta no forma parte de estas propiedades:
 * solo la lee el cliente de {@code integracion/}.
 *
 * @param url             dirección base del proyecto de Supabase ({@code SUPABASE_URL})
 * @param tiempoConexion  tiempo máximo para abrir la conexión
 * @param tiempoRespuesta tiempo máximo de cada operación, de la petición a la respuesta completa
 */
@ConfigurationProperties(prefix = "upsglam.storage")
public record StoragePropiedades(String url, Duration tiempoConexion, Duration tiempoRespuesta) {

	/** La dirección del proyecto sin la barra final, para unirla con las rutas de la API. */
	public String urlBase() {
		return url.endsWith("/") ? url.substring(0, url.length() - 1) : url;
	}
}
