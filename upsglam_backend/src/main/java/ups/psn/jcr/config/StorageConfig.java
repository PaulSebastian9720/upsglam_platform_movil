package ups.psn.jcr.config;

import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.client.reactive.ReactorClientHttpConnector;
import org.springframework.web.reactive.function.client.WebClient;
import io.netty.channel.ChannelOption;
import reactor.netty.http.client.HttpClient;

/**
 * {@code WebClient} de Supabase Storage, con el tiempo de conexión explícito y sin credenciales. El
 * límite de memoria de las respuestas es el de la imagen más grande que admite el bucket
 * {@code originales} (25 MB), porque el original se descarga para volver a procesarlo.
 */
@Configuration
@EnableConfigurationProperties(StoragePropiedades.class)
public class StorageConfig {

	/** Tamaño máximo de un archivo descargado: el de la imagen más grande que admite la API. */
	static final int DESCARGA_MAXIMA_BYTES = 25 * 1024 * 1024;

	@Bean
	WebClient clienteWebStorage(StoragePropiedades propiedades) {
		HttpClient http = HttpClient.create()
				.option(ChannelOption.CONNECT_TIMEOUT_MILLIS, (int) propiedades.tiempoConexion().toMillis());
		return WebClient.builder()
				.baseUrl(propiedades.urlBase())
				.clientConnector(new ReactorClientHttpConnector(http))
				.codecs(codecs -> codecs.defaultCodecs().maxInMemorySize(DESCARGA_MAXIMA_BYTES))
				.build();
	}
}
