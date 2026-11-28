package ups.psn.jcr.config;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.time.Duration;

import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.util.unit.DataSize;
import reactor.test.StepVerifier;
import ups.psn.jcr.integracion.ClienteGpu;

/** El {@code WebClient} real del servicio de GPU debe poder leer una imagen de varios megabytes. */
class GpuConfigTest {

	private HttpServer servidor;

	@BeforeEach
	void iniciarServidor() throws IOException {
		servidor = HttpServer.create(new InetSocketAddress(InetAddress.getLoopbackAddress(), 0), 0);
	}

	@AfterEach
	void detenerServidor() {
		servidor.stop(0);
	}

	private ClienteGpu cliente(DataSize maximo) {
		GpuPropiedades propiedades = new GpuPropiedades("http://127.0.0.1:" + servidor.getAddress().getPort(),
				Duration.ofSeconds(1), Duration.ofSeconds(2), Duration.ofSeconds(5), Duration.ofSeconds(10), Duration.ofSeconds(3), maximo);
		return new ClienteGpu(new GpuConfig().clienteWebGpu(propiedades), propiedades);
	}

	private void servirMegabytes(int megabytes) {
		byte[] imagen = new byte[megabytes * 1024 * 1024];
		servidor.createContext("/api/resultados/", intercambio -> {
			intercambio.getResponseHeaders().add("Content-Type", "image/jpeg");
			intercambio.sendResponseHeaders(200, imagen.length);
			intercambio.getResponseBody().write(imagen);
			intercambio.close();
		});
		servidor.start();
	}

	@Test
	void descargaUnResultadoMuyMayorQueElLimitePredeterminadoDeSpring() {
		servirMegabytes(8);

		StepVerifier.create(cliente(DataSize.ofMegabytes(50)).descargarResultado("abc123"))
				.assertNext(bytes -> assertThat(bytes).hasSize(8 * 1024 * 1024))
				.verifyComplete();
	}

	@Test
	void unResultadoMayorQueElMaximoConfiguradoResponde502() {
		servirMegabytes(2);

		StepVerifier.create(cliente(DataSize.ofMegabytes(1)).descargarResultado("abc123"))
				.expectErrorSatisfies(error -> assertThat(error).isInstanceOfSatisfying(
						ups.psn.jcr.integracion.ErrorGpu.class, e -> assertThat(e.codigo()).isEqualTo("error_procesamiento")))
				.verify();
	}
}
