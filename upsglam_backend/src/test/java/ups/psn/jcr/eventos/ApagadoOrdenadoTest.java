package ups.psn.jcr.eventos;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;

import org.junit.jupiter.api.Test;
import org.springframework.boot.WebApplicationType;
import org.springframework.boot.builder.SpringApplicationBuilder;
import org.springframework.boot.http.codec.autoconfigure.CodecsAutoConfiguration;
import org.springframework.boot.reactor.netty.autoconfigure.NettyReactiveWebServerAutoConfiguration;
import org.springframework.boot.web.server.context.WebServerApplicationContext;
import org.springframework.boot.webflux.autoconfigure.HttpHandlerAutoConfiguration;
import org.springframework.boot.webflux.autoconfigure.WebFluxAutoConfiguration;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.context.annotation.Configuration;
import org.springframework.context.annotation.Import;
import org.springframework.boot.autoconfigure.ImportAutoConfiguration;
import org.springframework.http.MediaType;
import org.springframework.http.codec.ServerSentEvent;
import org.springframework.core.io.buffer.DataBuffer;
import org.springframework.core.io.buffer.DataBufferUtils;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.reactive.function.client.WebClient;
import reactor.core.publisher.Flux;

/**
 * Ciclo de vida real: un servidor Netty con apagado ordenado y una conexión de eventos abierta. Al
 * cerrar el contexto, la conexión debe terminar con normalidad y el cierre no debe esperar el
 * plazo del apagado ordenado, que aquí es de 20 s.
 */
class ApagadoOrdenadoTest {

	@Configuration
	@ImportAutoConfiguration({ NettyReactiveWebServerAutoConfiguration.class, HttpHandlerAutoConfiguration.class,
			WebFluxAutoConfiguration.class, CodecsAutoConfiguration.class })
	@Import({ EventosConfig.class, EmisorEventosSse.class, EventosService.class, RutaDePrueba.class })
	static class Aplicacion {
	}

	@RestController
	static class RutaDePrueba {

		private final EventosService servicio;

		RutaDePrueba(EventosService servicio) {
			this.servicio = servicio;
		}

		@GetMapping(path = "/eventos", produces = MediaType.TEXT_EVENT_STREAM_VALUE)
		Flux<ServerSentEvent<Object>> eventos() {
			return servicio.suscribir(UUID.randomUUID());
		}
	}

	@Test
	void alCerrarElContextoLasConexionesDeEventosTerminanSinEsperarElPlazoDelApagado() throws Exception {
		try (ConfigurableApplicationContext contexto = new SpringApplicationBuilder(Aplicacion.class)
				.web(WebApplicationType.REACTIVE)
				.properties("server.port=0", "server.shutdown=graceful",
						"spring.lifecycle.timeout-per-shutdown-phase=20s", "spring.main.banner-mode=off")
				.registerShutdownHook(false)
				// Sin el application.yaml de la aplicación: ni su puerto ni su ruta base ni sus variables.
				.run("--spring.config.name=inexistente")) {
			int puerto = ((WebServerApplicationContext) contexto).getWebServer().getPort();
			CompletableFuture<Void> conectada = new CompletableFuture<>();
			CompletableFuture<Void> terminada = new CompletableFuture<>();
			AtomicReference<Throwable> error = new AtomicReference<>();
			var conexion = WebClient.create("http://localhost:" + puerto).get().uri("/eventos")
					.accept(MediaType.TEXT_EVENT_STREAM)
					.retrieve()
					// Se leen los bytes tal cual: un comentario SSE no produce un evento decodificado.
					.bodyToFlux(DataBuffer.class)
					.subscribe(bytes -> {
						DataBufferUtils.release(bytes);
						conectada.complete(null);
					}, e -> {
						error.set(e);
						terminada.complete(null);
					}, () -> terminada.complete(null));
			try {
				conectada.get(5, TimeUnit.SECONDS);
				assertThat(contexto.getBean(EmisorEventosSse.class).suscriptores()).isEqualTo(1);

				long inicio = System.nanoTime();
				contexto.close();
				Duration cierre = Duration.ofNanos(System.nanoTime() - inicio);

				assertThat(cierre).as("el cierre no espera a que el cliente se desconecte").isLessThan(Duration.ofSeconds(5));
				terminada.get(5, TimeUnit.SECONDS);
				assertThat(error.get()).as("la conexión termina con normalidad").isNull();
			}
			finally {
				conexion.dispose();
			}
		}
	}
}
