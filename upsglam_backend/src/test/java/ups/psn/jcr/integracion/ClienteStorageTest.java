package ups.psn.jcr.integracion;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.List;
import java.util.concurrent.atomic.AtomicReference;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.web.reactive.function.client.WebClient;
import reactor.test.StepVerifier;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.config.StoragePropiedades;

/** Prueba el cliente contra un servidor HTTP simulado, sin Supabase. */
class ClienteStorageTest {

	private static final String CLAVE = "sb_secret_clave_ficticia_de_pruebas";

	/** Lo que el servidor simulado recibió en la última petición. */
	private record Peticion(String metodo, String ruta, String apikey, String upsert, String tipo, String autorizacion,
			byte[] cuerpo) {
		String texto() {
			return new String(cuerpo, StandardCharsets.UTF_8);
		}
	}

	private HttpServer servidor;
	private final AtomicReference<Peticion> ultima = new AtomicReference<>();

	@BeforeEach
	void iniciarServidor() throws IOException {
		servidor = HttpServer.create(new InetSocketAddress(InetAddress.getLoopbackAddress(), 0), 0);
	}

	@AfterEach
	void detenerServidor() {
		servidor.stop(0);
	}

	private String urlServidor() {
		return "http://127.0.0.1:" + servidor.getAddress().getPort();
	}

	private ClienteStorage cliente(Duration tiempoRespuesta) {
		StoragePropiedades propiedades = new StoragePropiedades(urlServidor() + "/", Duration.ofSeconds(1), tiempoRespuesta);
		return new ClienteStorage(WebClient.builder().baseUrl(propiedades.urlBase()).build(), propiedades, CLAVE);
	}

	private ClienteStorage cliente() {
		return cliente(Duration.ofSeconds(3));
	}

	private void responder(int estado, String cuerpo) {
		servidor.createContext("/", intercambio -> {
			registrar(intercambio);
			byte[] bytes = cuerpo.getBytes(StandardCharsets.UTF_8);
			intercambio.getResponseHeaders().add("Content-Type", "application/json");
			intercambio.sendResponseHeaders(estado, bytes.length == 0 ? -1 : bytes.length);
			if (bytes.length > 0) {
				intercambio.getResponseBody().write(bytes);
			}
			intercambio.close();
		});
		servidor.start();
	}

	private void registrar(HttpExchange intercambio) throws IOException {
		ultima.set(new Peticion(intercambio.getRequestMethod(), intercambio.getRequestURI().getRawPath(),
				intercambio.getRequestHeaders().getFirst("apikey"), intercambio.getRequestHeaders().getFirst("x-upsert"),
				intercambio.getRequestHeaders().getFirst("Content-Type"),
				intercambio.getRequestHeaders().getFirst("Authorization"), intercambio.getRequestBody().readAllBytes()));
	}

	private static void esStorageNoDisponible(Throwable error) {
		assertThat(error).isInstanceOfSatisfying(ErrorApi.class, e -> {
			assertThat(e.estado()).isEqualTo(HttpStatus.BAD_GATEWAY);
			assertThat(e.codigo()).isEqualTo("storage_no_disponible");
			assertThat(e.getMessage()).doesNotContain(CLAVE);
		});
	}

	// subir ------------------------------------------------------------------------------------

	@Test
	void subirEnviaLaClaveEnApikeyYUpsertFalse() {
		responder(200, "{\"Key\":\"avatares/u/a.png\"}");
		byte[] contenido = { (byte) 0x89, 'P', 'N', 'G', 1, 2, 3 };

		StepVerifier.create(cliente().subir("avatares", "u/a.png", MediaType.IMAGE_PNG, contenido))
				.verifyComplete();

		Peticion p = ultima.get();
		assertThat(p.metodo()).isEqualTo("POST");
		assertThat(p.ruta()).isEqualTo("/storage/v1/object/avatares/u/a.png");
		assertThat(p.apikey()).isEqualTo(CLAVE);
		assertThat(p.upsert()).isEqualTo("false");
		assertThat(p.tipo()).isEqualTo("image/png");
		assertThat(p.cuerpo()).isEqualTo(contenido);
	}

	@Test
	void subirNoEnviaLaClaveComoTokenDePortador() {
		responder(200, "{}");

		StepVerifier.create(cliente().subir("avatares", "u/a.jpg", MediaType.IMAGE_JPEG, new byte[] { 1 }))
				.verifyComplete();

		assertThat(ultima.get().autorizacion()).isNull();
	}

	@ParameterizedTest
	@ValueSource(ints = { 400, 401, 403, 404, 409, 413, 429, 500, 502, 503 })
	void subirTraduceCualquierErrorDeStorageA502(int estado) {
		responder(estado, "{\"message\":\"detalle interno " + CLAVE + "\"}");

		StepVerifier.create(cliente().subir("avatares", "u/a.jpg", MediaType.IMAGE_JPEG, new byte[] { 1 }))
				.expectErrorSatisfies(ClienteStorageTest::esStorageNoDisponible)
				.verify();
	}

	@Test
	void subirTraduceUnServicioInaccesibleA502() {
		ClienteStorage cliente = cliente();
		servidor.start();
		servidor.stop(0);

		StepVerifier.create(cliente.subir("avatares", "u/a.jpg", MediaType.IMAGE_JPEG, new byte[] { 1 }))
				.expectErrorSatisfies(ClienteStorageTest::esStorageNoDisponible)
				.verify();
	}

	@Test
	void subirTraduceUnTiempoAgotadoA502() {
		servidor.createContext("/", intercambio -> {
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

		StepVerifier.create(cliente(Duration.ofMillis(300)).subir("avatares", "u/a.jpg", MediaType.IMAGE_JPEG, new byte[] { 1 }))
				.expectErrorSatisfies(ClienteStorageTest::esStorageNoDisponible)
				.verify();
	}

	@ParameterizedTest
	@ValueSource(strings = { "../otra/a.jpg", "/u/a.jpg", "u/a b.jpg", "u/a.jpg?x=1", "u/%2e%2e/a.jpg", "u/a.jpg#x" })
	void subirRechazaRutasQueAlteranLaDireccion(String ruta) {
		responder(200, "{}");

		StepVerifier.create(cliente().subir("avatares", ruta, MediaType.IMAGE_JPEG, new byte[] { 1 }))
				.expectError(IllegalArgumentException.class)
				.verify();
		assertThat(ultima.get()).isNull();
	}

	// descargar --------------------------------------------------------------------------------

	@Test
	void descargarPideElObjetoConLaClaveEnApikeyYDevuelveLosBytes() {
		byte[] contenido = { (byte) 0x89, 'P', 'N', 'G', 1, 2, 3 };
		servidor.createContext("/", intercambio -> {
			registrar(intercambio);
			intercambio.getResponseHeaders().add("Content-Type", "image/png");
			intercambio.sendResponseHeaders(200, contenido.length);
			intercambio.getResponseBody().write(contenido);
			intercambio.close();
		});
		servidor.start();

		StepVerifier.create(cliente().descargar("originales", "u/p.png"))
				.assertNext(bytes -> assertThat(bytes).isEqualTo(contenido))
				.verifyComplete();

		Peticion p = ultima.get();
		assertThat(p.metodo()).isEqualTo("GET");
		assertThat(p.ruta()).isEqualTo("/storage/v1/object/originales/u/p.png");
		assertThat(p.apikey()).isEqualTo(CLAVE);
		assertThat(p.autorizacion()).isNull();
	}

	@ParameterizedTest
	@ValueSource(ints = { 400, 401, 403, 404, 500, 503 })
	void descargarTraduceCualquierErrorDeStorageA502(int estado) {
		responder(estado, "{\"message\":\"detalle interno " + CLAVE + "\"}");

		StepVerifier.create(cliente().descargar("originales", "u/p.png"))
				.expectErrorSatisfies(ClienteStorageTest::esStorageNoDisponible)
				.verify();
	}

	@Test
	void descargarUnArchivoVacioEs502() {
		responder(200, "");

		StepVerifier.create(cliente().descargar("originales", "u/p.png"))
				.expectErrorSatisfies(ClienteStorageTest::esStorageNoDisponible)
				.verify();
	}

	@Test
	void descargarRechazaRutasQueAlteranLaDireccion() {
		responder(200, "x");

		StepVerifier.create(cliente().descargar("originales", "../otra/p.png"))
				.expectError(IllegalArgumentException.class)
				.verify();
		assertThat(ultima.get()).isNull();
	}

	// firmarUrl --------------------------------------------------------------------------------

	@Test
	void firmarEnviaExpiresInDeUnaHoraYDevuelveLaUrlCompleta() {
		responder(200, "{\"signedURL\":\"/object/sign/originales/u/p.jpg?token=abc\"}");

		StepVerifier.create(cliente().firmarUrl("originales", "u/p.jpg"))
				.expectNext(urlServidor() + "/storage/v1/object/sign/originales/u/p.jpg?token=abc")
				.verifyComplete();

		Peticion p = ultima.get();
		assertThat(p.metodo()).isEqualTo("POST");
		assertThat(p.ruta()).isEqualTo("/storage/v1/object/sign/originales/u/p.jpg");
		assertThat(p.apikey()).isEqualTo(CLAVE);
		assertThat(p.tipo()).startsWith("application/json");
		assertThat(p.texto()).contains("\"expiresIn\":3600");
		assertThat(ClienteStorage.VIGENCIA_FIRMA_SEGUNDOS).isEqualTo(3600);
	}

	@Test
	void firmarTraduceUnErrorDeStorageA502() {
		responder(404, "{\"message\":\"Object not found\"}");

		StepVerifier.create(cliente().firmarUrl("originales", "u/p.jpg"))
				.expectErrorSatisfies(ClienteStorageTest::esStorageNoDisponible)
				.verify();
	}

	@Test
	void firmarSinUrlEnLaRespuestaResponde502() {
		responder(200, "{}");

		StepVerifier.create(cliente().firmarUrl("originales", "u/p.jpg"))
				.expectErrorSatisfies(ClienteStorageTest::esStorageNoDisponible)
				.verify();
	}

	@Test
	void firmarConUnCuerpoQueNoEsJsonResponde502() {
		responder(200, "no es json");

		StepVerifier.create(cliente().firmarUrl("originales", "u/p.jpg"))
				.expectErrorSatisfies(ClienteStorageTest::esStorageNoDisponible)
				.verify();
	}

	// eliminar ---------------------------------------------------------------------------------

	@Test
	void eliminarEnviaLasRutasEnPrefixes() {
		responder(200, "[]");

		StepVerifier.create(cliente().eliminar("avatares", List.of("u/a.png", "u/b.jpg")))
				.verifyComplete();

		Peticion p = ultima.get();
		assertThat(p.metodo()).isEqualTo("DELETE");
		assertThat(p.ruta()).isEqualTo("/storage/v1/object/avatares");
		assertThat(p.apikey()).isEqualTo(CLAVE);
		assertThat(p.texto()).isEqualTo("{\"prefixes\":[\"u/a.png\",\"u/b.jpg\"]}");
	}

	@ParameterizedTest
	@ValueSource(ints = { 400, 403, 500, 503 })
	void eliminarTraduceCualquierErrorDeStorageA502(int estado) {
		responder(estado, "{}");

		StepVerifier.create(cliente().eliminar("avatares", List.of("u/a.png")))
				.expectErrorSatisfies(ClienteStorageTest::esStorageNoDisponible)
				.verify();
	}

	@Test
	void eliminarRechazaRutasQueAlteranLaDireccion() {
		responder(200, "[]");

		StepVerifier.create(cliente().eliminar("avatares", List.of("../b/a.png")))
				.expectError(IllegalArgumentException.class)
				.verify();
		assertThat(ultima.get()).isNull();
	}

	// URL públicas -----------------------------------------------------------------------------

	@Test
	void laUrlPublicaSeConstruyeSinConsultarAStorage() {
		assertThat(cliente().urlPublica("avatares", "u/a.png"))
				.isEqualTo(urlServidor() + "/storage/v1/object/public/avatares/u/a.png");
		assertThat(ultima.get()).isNull();
	}

	@Test
	void laRutaSeRecuperaDeLaUrlPublica() {
		ClienteStorage cliente = cliente();

		assertThat(cliente.rutaDeUrlPublica("avatares", cliente.urlPublica("avatares", "u/a.png"))).contains("u/a.png");
	}

	@ParameterizedTest
	@ValueSource(strings = { "https://otro.sitio.test/storage/v1/object/public/avatares/u/a.png", "", "u/a.png",
			"/storage/v1/object/public/avatares/u/a.png" })
	void unaUrlDeOtroProyectoNoTieneRuta(String url) {
		assertThat(cliente().rutaDeUrlPublica("avatares", url)).isEmpty();
	}

	@Test
	void unaUrlDeOtroBucketOConRecorridoNoTieneRuta() {
		ClienteStorage cliente = cliente();

		assertThat(cliente.rutaDeUrlPublica("avatares", urlServidor() + "/storage/v1/object/public/resultados/u/a.jpg")).isEmpty();
		assertThat(cliente.rutaDeUrlPublica("avatares", urlServidor() + "/storage/v1/object/public/avatares/../resultados/a.jpg"))
				.isEmpty();
		assertThat(cliente.rutaDeUrlPublica("avatares", null)).isEmpty();
	}
}
