package ups.psn.jcr.config;

import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.client.reactive.ReactorClientHttpConnector;
import org.springframework.web.reactive.function.client.WebClient;
import io.netty.channel.ChannelOption;
import reactor.netty.http.client.HttpClient;

/**
 * {@code WebClient} del servicio de GPU, con el tiempo de conexión explícito y un límite de memoria
 * para las respuestas igual al de la imagen más grande que admite Storage (el predeterminado,
 * 256 KB, rechazaría cualquier resultado).
 */
@Configuration
@EnableConfigurationProperties(GpuPropiedades.class)
public class GpuConfig {

	@Bean
	WebClient clienteWebGpu(GpuPropiedades propiedades) {
		HttpClient http = HttpClient.create()
				.option(ChannelOption.CONNECT_TIMEOUT_MILLIS, (int) propiedades.tiempoConexion().toMillis());
		return WebClient.builder()
				.baseUrl(propiedades.url())
				.clientConnector(new ReactorClientHttpConnector(http))
				.codecs(codecs -> codecs.defaultCodecs()
						.maxInMemorySize((int) propiedades.tamanoMaximoResultado().toBytes()))
				.build();
	}
}
