package ups.psn.jcr.config;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.function.IntFunction;

import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.util.unit.DataSize;
import reactor.test.StepVerifier;
import ups.psn.jcr.integracion.ClienteGpu;
import ups.psn.jcr.integracion.ErrorGpu;

/**
 * Comportamiento de las conexiones del {@code WebClient} real del servicio de GPU. Un servidor
 * HTTP mínimo sobre sockets permite cerrar una conexión sin responder, algo que el servidor HTTP
 * del JDK no ofrece.
 */
class GpuConexionesTest {

	private static final byte[] JPEG = { (byte) 0xFF, (byte) 0xD8, (byte) 0xFF, 1, 2, 3 };

	private ServidorMinimo servidor;

	@AfterEach
	void detenerServidor() throws IOException {
		if (servidor != null) {
			servidor.close();
		}
	}

	private ClienteGpu cliente(Duration tiempoInactividad) {
		GpuPropiedades propiedades = new GpuPropiedades("http://127.0.0.1:" + servidor.puerto(),
				Duration.ofSeconds(1), Duration.ofSeconds(2), Duration.ofSeconds(5), Duration.ofSeconds(10),
				tiempoInactividad, DataSize.ofMegabytes(50));
		return new ClienteGpu(new GpuConfig().clienteWebGpu(propiedades), propiedades);
	}

	private static void descargarYComprobar(ClienteGpu cliente) {
		StepVerifier.create(cliente.descargarResultado("abc123"))
				.assertNext(bytes -> assertThat(bytes).isEqualTo(JPEG))
				.verifyComplete();
	}

	private static byte[] respuesta(int estado, String tipo, byte[] cuerpo) {
		byte[] cabecera = ("HTTP/1.1 " + estado + " X\r\nContent-Type: " + tipo + "\r\nContent-Length: "
				+ cuerpo.length + "\r\n\r\n").getBytes(StandardCharsets.ISO_8859_1);
		byte[] todo = new byte[cabecera.length + cuerpo.length];
		System.arraycopy(cabecera, 0, todo, 0, cabecera.length);
		System.arraycopy(cuerpo, 0, todo, cabecera.length, cuerpo.length);
		return todo;
	}

	@Test
	void repiteUnaVezLaDescargaSiLaConexionSeCierraAntesDeResponder() throws IOException {
		// La primera conexión se cierra tras recibir la petición; la segunda responde.
		servidor = new ServidorMinimo(conexion -> conexion == 1 ? null : respuesta(200, "image/jpeg", JPEG));

		StepVerifier.create(cliente(Duration.ofSeconds(3)).descargarResultado("abc123"))
				.assertNext(bytes -> assertThat(bytes).isEqualTo(JPEG))
				.verifyComplete();

		assertThat(servidor.conexiones()).hasValue(2);
		assertThat(servidor.peticiones()).hasValue(2);
	}

	@Test
	void noRepiteMasDeUnaVezSiLaConexionVuelveACerrarse() throws IOException {
		servidor = new ServidorMinimo(conexion -> null);

		StepVerifier.create(cliente(Duration.ofSeconds(3)).descargarResultado("abc123"))
				.expectErrorSatisfies(error -> assertThat(error).isInstanceOfSatisfying(ErrorGpu.class, e -> {
					assertThat(e.estado()).isEqualTo(HttpStatus.SERVICE_UNAVAILABLE);
					assertThat(e.codigo()).isEqualTo("gpu_no_disponible");
				}))
				.verify(Duration.ofSeconds(10));

		assertThat(servidor.peticiones()).hasValue(2);
	}

	@Test
	void noRepiteUnaDescargaQueElServicioRespondioConError() throws IOException {
		servidor = new ServidorMinimo(conexion -> respuesta(404, "application/json",
				"{\"error\":\"resultado_no_encontrado\",\"detalle\":\"x\"}".getBytes(StandardCharsets.UTF_8)));

		StepVerifier.create(cliente(Duration.ofSeconds(3)).descargarResultado("abc123"))
				.expectErrorSatisfies(error -> assertThat(error).isInstanceOfSatisfying(ErrorGpu.class,
						e -> assertThat(e.codigo()).isEqualTo("error_procesamiento")))
				.verify(Duration.ofSeconds(10));

		assertThat(servidor.peticiones()).hasValue(1);
	}

	@Test
	void unaConexionInactivaMasQueElLimiteSeDescartaYSeAbreOtra() throws Exception {
		servidor = new ServidorMinimo(conexion -> respuesta(200, "image/jpeg", JPEG));
		ClienteGpu cliente = cliente(Duration.ofMillis(200));

		descargarYComprobar(cliente);
		Thread.sleep(700);
		descargarYComprobar(cliente);

		assertThat(servidor.conexiones()).hasValue(2);
	}

	@Test
	void unaConexionActivaSeReutilizaDentroDelLimite() throws Exception {
		servidor = new ServidorMinimo(conexion -> respuesta(200, "image/jpeg", JPEG));
		ClienteGpu cliente = cliente(Duration.ofSeconds(30));

		descargarYComprobar(cliente);
		Thread.sleep(700);
		descargarYComprobar(cliente);

		assertThat(servidor.conexiones()).hasValue(1);
	}

	/**
	 * Servidor HTTP/1.1 con conexiones persistentes. Por cada petición pide el comportamiento al
	 * número de la conexión (desde 1): los bytes de la respuesta, o {@code null} para cerrar la
	 * conexión sin responder.
	 */
	private static final class ServidorMinimo implements AutoCloseable {

		private final ServerSocket socket;
		private final IntFunction<byte[]> comportamiento;
		private final AtomicInteger conexiones = new AtomicInteger();
		private final AtomicInteger peticiones = new AtomicInteger();

		ServidorMinimo(IntFunction<byte[]> comportamiento) throws IOException {
			this.socket = new ServerSocket(0, 10, InetAddress.getLoopbackAddress());
			this.comportamiento = comportamiento;
			Thread aceptador = new Thread(this::aceptar, "servidor-minimo");
			aceptador.setDaemon(true);
			aceptador.start();
		}

		int puerto() {
			return socket.getLocalPort();
		}

		AtomicInteger conexiones() {
			return conexiones;
		}

		AtomicInteger peticiones() {
			return peticiones;
		}

		private void aceptar() {
			try {
				while (!socket.isClosed()) {
					Socket conexion = socket.accept();
					int numero = conexiones.incrementAndGet();
					Thread atencion = new Thread(() -> atender(conexion, numero), "servidor-minimo-" + numero);
					atencion.setDaemon(true);
					atencion.start();
				}
			}
			catch (IOException e) {
				// El servidor se cerró al terminar la prueba.
			}
		}

		private void atender(Socket conexion, int numero) {
			try (conexion) {
				InputStream entrada = conexion.getInputStream();
				OutputStream salida = conexion.getOutputStream();
				while (leerCabecera(entrada)) {
					peticiones.incrementAndGet();
					byte[] respuesta = comportamiento.apply(numero);
					if (respuesta == null) {
						return;
					}
					salida.write(respuesta);
					salida.flush();
				}
			}
			catch (IOException e) {
				// El cliente cerró la conexión.
			}
		}

		/** Lee hasta el final de la cabecera de una petición sin cuerpo; falso si la conexión terminó. */
		private static boolean leerCabecera(InputStream entrada) throws IOException {
			int coincidencias = 0;
			int leido;
			while ((leido = entrada.read()) != -1) {
				coincidencias = leido == "\r\n\r\n".charAt(coincidencias) ? coincidencias + 1
						: (leido == '\r' ? 1 : 0);
				if (coincidencias == 4) {
					return true;
				}
			}
			return false;
		}

		@Override
		public void close() throws IOException {
			socket.close();
		}
	}
}
