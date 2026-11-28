package ups.psn.jcr.config;

import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.client.reactive.ReactorClientHttpConnector;
import org.springframework.web.reactive.function.client.WebClient;
import io.netty.channel.ChannelOption;
import reactor.netty.http.client.HttpClient;
import reactor.netty.resources.ConnectionProvider;

/**
 * {@code WebClient} del servicio de GPU, con el tiempo de conexión explícito y un límite de memoria
 * para las respuestas igual al de la imagen más grande que admite Storage (el predeterminado,
 * 256 KB, rechazaría cualquier resultado).
 *
 * <p>Las conexiones se reutilizan, pero una conexión sin uso se descarta pasado
 * {@code upsglam.gpu.tiempo-inactividad}, que es menor que el keep-alive del servicio. Sin ese
 * límite, una conexión que el servicio ya cerró por inactividad se reutiliza y la petición falla
 * con {@code PrematureCloseException}.
 */
@Configuration
@EnableConfigurationProperties(GpuPropiedades.class)
public class GpuConfig {

	@Bean
	WebClient clienteWebGpu(GpuPropiedades propiedades) {
		ConnectionProvider conexiones = ConnectionProvider.builder("gpu")
				.maxIdleTime(propiedades.tiempoInactividad())
				// Descarta en segundo plano las conexiones vencidas, sin esperar a la próxima petición.
				.evictInBackground(propiedades.tiempoInactividad())
				.build();
		HttpClient http = HttpClient.create(conexiones)
				.option(ChannelOption.CONNECT_TIMEOUT_MILLIS, (int) propiedades.tiempoConexion().toMillis());
		return WebClient.builder()
				.baseUrl(propiedades.url())
				.clientConnector(new ReactorClientHttpConnector(http))
				.codecs(codecs -> codecs.defaultCodecs()
						.maxInMemorySize((int) propiedades.tamanoMaximoResultado().toBytes()))
				.build();
	}
}
