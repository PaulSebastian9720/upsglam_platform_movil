package ups.psn.jcr.config;

import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.client.reactive.ReactorClientHttpConnector;
import org.springframework.web.reactive.function.client.WebClient;
import io.netty.channel.ChannelOption;
import reactor.netty.http.client.HttpClient;

/** {@code WebClient} de Supabase Storage, con el tiempo de conexión explícito y sin credenciales. */
@Configuration
@EnableConfigurationProperties(StoragePropiedades.class)
public class StorageConfig {

	@Bean
	WebClient clienteWebStorage(StoragePropiedades propiedades) {
		HttpClient http = HttpClient.create()
				.option(ChannelOption.CONNECT_TIMEOUT_MILLIS, (int) propiedades.tiempoConexion().toMillis());
		return WebClient.builder()
				.baseUrl(propiedades.urlBase())
				.clientConnector(new ReactorClientHttpConnector(http))
				.build();
	}
}
