package ups.psn.jcr.integracion;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Duration;

import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.web.reactive.function.client.WebClient;
import reactor.test.StepVerifier;
import ups.psn.jcr.config.GpuPropiedades;

/** Prueba el cliente contra un servidor HTTP simulado, sin servicio de GPU real. */
class ClienteGpuTest {

	private HttpServer servidor;
	private volatile String rutaConsultada;

	@BeforeEach
	void iniciarServidor() throws IOException {
		servidor = HttpServer.create(new InetSocketAddress(InetAddress.getLoopbackAddress(), 0), 0);
	}

	@AfterEach
	void detenerServidor() {
		servidor.stop(0);
	}

	private ClienteGpu cliente(Duration tiempoSalud) {
		GpuPropiedades propiedades = new GpuPropiedades("http://127.0.0.1:" + servidor.getAddress().getPort(),
				Duration.ofSeconds(1), tiempoSalud);
		return new ClienteGpu(WebClient.builder().baseUrl(propiedades.url()).build(), propiedades);
	}

	private void responder(int estado, String cuerpo) {
		servidor.createContext("/api/salud", intercambio -> {
			rutaConsultada = intercambio.getRequestURI().getPath();
			byte[] bytes = cuerpo.getBytes(StandardCharsets.UTF_8);
			intercambio.getResponseHeaders().add("Content-Type", "application/json");
			intercambio.sendResponseHeaders(estado, bytes.length);
			intercambio.getResponseBody().write(bytes);
			intercambio.close();
		});
		servidor.start();
	}

	@Test
	void informaDisponibleCuandoElServicioResponde200() {
		responder(200, "{\"gpu_disponible\":true}");

		StepVerifier.create(cliente(Duration.ofSeconds(2)).disponible())
				.expectNext(true)
				.verifyComplete();
		assertThat(rutaConsultada).isEqualTo("/api/salud");
	}

	@Test
	void informaNoDisponibleCuandoElServicioResponde503() {
		responder(503, "{\"gpu_disponible\":false}");

		StepVerifier.create(cliente(Duration.ofSeconds(2)).disponible())
				.expectNext(false)
				.verifyComplete();
	}

	@Test
	void informaNoDisponibleCuandoElServicioNoEstaAccesible() {
		ClienteGpu cliente = cliente(Duration.ofSeconds(2));
		// Se libera el puerto antes de consultar: la conexión se rechaza de inmediato.
		servidor.start();
		servidor.stop(0);

		StepVerifier.create(cliente.disponible())
				.expectNext(false)
				.verifyComplete();
	}

	@Test
	void informaNoDisponibleCuandoElServicioTardaDemasiado() {
		servidor.createContext("/api/salud", intercambio -> {
			try {
				Thread.sleep(1500);
				intercambio.sendResponseHeaders(200, -1);
			} catch (InterruptedException | IOException e) {
				// El cliente ya cerró la conexión por exceder el tiempo de espera.
			} finally {
				intercambio.close();
			}
		});
		servidor.start();

		StepVerifier.create(cliente(Duration.ofMillis(300)).disponible())
				.expectNext(false)
				.verifyComplete();
	}
}
