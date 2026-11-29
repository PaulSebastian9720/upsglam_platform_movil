package ups.psn.jcr.integracion;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.HttpStatus;
import org.springframework.util.unit.DataSize;
import org.springframework.web.reactive.function.client.WebClient;
import reactor.test.StepVerifier;
import ups.psn.jcr.comun.FormatoImagen;
import ups.psn.jcr.config.GpuPropiedades;

/** Prueba el cliente contra un servidor HTTP simulado, sin servicio de GPU real. */
class ClienteGpuTest {

	private static final String RESPUESTA_OK = """
			{
			  "id": "0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f",
			  "estado": "ok",
			  "filtro": "laplaciano",
			  "parametros": {"intensidad": 6.0},
			  "ancho": 1920,
			  "alto": 1280,
			  "metricas": {
			    "bloque": [16, 16, 1],
			    "grid": [120, 80],
			    "hilos_lanzados": 4915200,
			    "ms_kernel": 4.46,
			    "ms_cpu_gpu": 3.3,
			    "ms_gpu_cpu": 3.2,
			    "kernels": [
			      {"kernel": "convolucion_gris", "bloque": [16, 16, 1], "grid": [120, 80], "hilos": 2457600, "ms": 1.1},
			      {"kernel": "convolucion_gris", "bloque": [16, 16, 1], "grid": [120, 80], "hilos": 2457600, "ms": 3.36}
			    ]
			  },
			  "tiempos_ms": {"decodificacion": 46.3, "cola": 0.1, "gpu": 37.2, "codificacion": 11.0, "total": 94.8},
			  "url_resultado": "/api/resultados/0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f",
			  "campo_nuevo": "ignorado"
			}
			""";

	private static final byte[] PNG = { (byte) 0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3, 4, 5 };

	/** Lo que el servidor simulado recibió en la última petición. */
	private record Peticion(String metodo, String ruta, String tipo, String cuerpo) {
	}

	private HttpServer servidor;
	private final AtomicReference<Peticion> ultima = new AtomicReference<>();
	private final AtomicInteger peticiones = new AtomicInteger();

	@BeforeEach
	void iniciarServidor() throws IOException {
		servidor = HttpServer.create(new InetSocketAddress(InetAddress.getLoopbackAddress(), 0), 0);
	}

	@AfterEach
	void detenerServidor() {
		servidor.stop(0);
	}

	private ClienteGpu cliente(Duration tiempoSalud, Duration tiempoProcesar, Duration tiempoDescarga) {
		GpuPropiedades propiedades = new GpuPropiedades("http://127.0.0.1:" + servidor.getAddress().getPort(),
				Duration.ofSeconds(1), tiempoSalud, tiempoProcesar, tiempoDescarga, Duration.ofSeconds(3), DataSize.ofMegabytes(50));
		return new ClienteGpu(WebClient.builder().baseUrl(propiedades.url()).build(), propiedades);
	}

	private ClienteGpu cliente(Duration tiempoSalud) {
		return cliente(tiempoSalud, Duration.ofSeconds(5), Duration.ofSeconds(5));
	}

	private ClienteGpu cliente() {
		return cliente(Duration.ofSeconds(2));
	}

	private void registrar(HttpExchange intercambio) throws IOException {
		peticiones.incrementAndGet();
		ultima.set(new Peticion(intercambio.getRequestMethod(), intercambio.getRequestURI().getPath(),
				intercambio.getRequestHeaders().getFirst("Content-Type"),
				new String(intercambio.getRequestBody().readAllBytes(), StandardCharsets.ISO_8859_1)));
	}

	private void responder(String ruta, int estado, String tipo, byte[] cuerpo) {
		servidor.createContext(ruta, intercambio -> {
			registrar(intercambio);
			intercambio.getResponseHeaders().add("Content-Type", tipo);
			intercambio.sendResponseHeaders(estado, cuerpo.length == 0 ? -1 : cuerpo.length);
			if (cuerpo.length > 0) {
				intercambio.getResponseBody().write(cuerpo);
			}
			intercambio.close();
		});
		servidor.start();
	}

	private void responder(String ruta, int estado, String cuerpoJson) {
		responder(ruta, estado, "application/json", cuerpoJson.getBytes(StandardCharsets.UTF_8));
	}

	/** Responde con un error del servicio, con la cabecera {@code X-Request-Id} indicada (o sin ella si es nula). */
	private void responderConCabecera(String ruta, int estado, String cabecera, String cuerpoJson) {
		servidor.createContext(ruta, intercambio -> {
			registrar(intercambio);
			byte[] cuerpo = cuerpoJson.getBytes(StandardCharsets.UTF_8);
			intercambio.getResponseHeaders().add("Content-Type", "application/json");
			if (cabecera != null) {
				intercambio.getResponseHeaders().add("X-Request-Id", cabecera);
			}
			intercambio.sendResponseHeaders(estado, cuerpo.length);
			intercambio.getResponseBody().write(cuerpo);
			intercambio.close();
		});
		servidor.start();
	}

	/** El servicio responde después del tiempo de espera del cliente. */
	private void responderTarde(String ruta) {
		servidor.createContext(ruta, intercambio -> {
			try {
				registrar(intercambio);
				Thread.sleep(1500);
				intercambio.sendResponseHeaders(200, -1);
			} catch (InterruptedException | IOException e) {
				// El cliente ya cerró la conexión por exceder el tiempo de espera.
			} finally {
				intercambio.close();
			}
		});
		servidor.start();
	}

	private static String errorServicio(String codigo) {
		return "{\"id\":\"6c67442aaa9b4838894b1eba38dc9d11\",\"estado\":\"error\",\"error\":\"" + codigo
				+ "\",\"detalle\":\"Texto del servicio sobre " + codigo + "\",\"metricas\":null}";
	}

	private void esError(Throwable error, HttpStatus estado, String codigo) {
		assertThat(error).isInstanceOfSatisfying(ErrorGpu.class, e -> {
			assertThat(e.estado()).isEqualTo(estado);
			assertThat(e.codigo()).isEqualTo(codigo);
		});
	}

	// salud ------------------------------------------------------------------------------------

	@Test
	void informaDisponibleCuandoElServicioResponde200() {
		responder("/api/salud", 200, "{\"gpu_disponible\":true}");

		StepVerifier.create(cliente().disponible())
				.expectNext(true)
				.verifyComplete();
		assertThat(ultima.get().ruta()).isEqualTo("/api/salud");
	}

	@Test
	void informaNoDisponibleCuandoElServicioResponde503() {
		responder("/api/salud", 503, "{\"gpu_disponible\":false}");

		StepVerifier.create(cliente().disponible())
				.expectNext(false)
				.verifyComplete();
	}

	@Test
	void informaNoDisponibleCuandoElServicioNoEstaAccesible() {
		ClienteGpu cliente = cliente();
		// Se libera el puerto antes de consultar: la conexión se rechaza de inmediato.
		servidor.start();
		servidor.stop(0);

		StepVerifier.create(cliente.disponible())
				.expectNext(false)
				.verifyComplete();
	}

	@Test
	void informaNoDisponibleCuandoElServicioTardaDemasiado() {
		responderTarde("/api/salud");

		StepVerifier.create(cliente(Duration.ofMillis(300)).disponible())
				.expectNext(false)
				.verifyComplete();
	}

	// procesar: caso correcto ------------------------------------------------------------------

	@Test
	void procesarDevuelveLaRespuestaConLasMetricas() {
		responder("/api/procesar", 200, RESPUESTA_OK);

		StepVerifier.create(cliente().procesar(PNG, FormatoImagen.PNG, "laplaciano", Map.of("intensidad", "6")))
				.assertNext(respuesta -> {
					assertThat(respuesta.id()).isEqualTo("0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f");
					assertThat(respuesta.estado()).isEqualTo("ok");
					assertThat(respuesta.filtro()).isEqualTo("laplaciano");
					assertThat(respuesta.parametros()).containsEntry("intensidad", 6.0);
					assertThat(respuesta.ancho()).isEqualTo(1920);
					assertThat(respuesta.alto()).isEqualTo(1280);
					assertThat(respuesta.metricas().bloque()).containsExactly(16, 16, 1);
					assertThat(respuesta.metricas().grid()).containsExactly(120, 80);
					assertThat(respuesta.metricas().hilosLanzados()).isEqualTo(4915200L);
					assertThat(respuesta.metricas().msKernel()).isEqualTo(4.46);
					assertThat(respuesta.metricas().msCpuGpu()).isEqualTo(3.3);
					assertThat(respuesta.metricas().msGpuCpu()).isEqualTo(3.2);
					assertThat(respuesta.metricas().kernels()).hasSize(2);
					assertThat(respuesta.metricas().kernels().get(1).kernel()).isEqualTo("convolucion_gris");
					assertThat(respuesta.metricas().kernels().get(1).hilos()).isEqualTo(2457600L);
					assertThat(respuesta.metricas().kernels().get(1).ms()).isEqualTo(3.36);
					assertThat(respuesta.tiemposMs()).containsEntry("total", 94.8).containsEntry("gpu", 37.2);
					assertThat(respuesta.urlResultado()).isEqualTo("/api/resultados/0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f");
				})
				.verifyComplete();
	}

	@Test
	void procesarEnviaLaImagenElFiltroYLosParametrosComoMultipart() {
		responder("/api/procesar", 200, RESPUESTA_OK);
		Map<String, String> parametros = new LinkedHashMap<>();
		parametros.put("intensidad", "6");

		StepVerifier.create(cliente().procesar(PNG, FormatoImagen.PNG, "laplaciano", parametros))
				.expectNextCount(1)
				.verifyComplete();

		Peticion p = ultima.get();
		assertThat(p.metodo()).isEqualTo("POST");
		assertThat(p.ruta()).isEqualTo("/api/procesar");
		assertThat(p.tipo()).startsWith("multipart/form-data");
		assertThat(p.cuerpo())
				.contains("name=\"imagen\"; filename=\"imagen.png\"")
				.contains("Content-Type: image/png")
				.contains(new String(PNG, StandardCharsets.ISO_8859_1))
				.containsPattern("name=\"filtro\"\\r\\n(Content-Type: [^\\r]*\\r\\n)?(Content-Length: [^\\r]*\\r\\n)?\\r\\nlaplaciano")
				.containsPattern("name=\"intensidad\"\\r\\n(Content-Type: [^\\r]*\\r\\n)?(Content-Length: [^\\r]*\\r\\n)?\\r\\n6\\r\\n");
	}

	@Test
	void procesarSinParametrosSoloEnviaLaImagenYElFiltro() {
		responder("/api/procesar", 200, RESPUESTA_OK);

		StepVerifier.create(cliente().procesar(PNG, FormatoImagen.WEBP, "ups", Map.of()))
				.expectNextCount(1)
				.verifyComplete();

		assertThat(ultima.get().cuerpo())
				.contains("filename=\"imagen.webp\"")
				.contains("name=\"filtro\"")
				.doesNotContain("name=\"nivel\"")
				.doesNotContain("name=\"intensidad\"")
				.doesNotContain("name=\"direccion\"");
	}

	// procesar: errores del servicio -----------------------------------------------------------

	@ParameterizedTest(name = "{0} {1} -> {2} {3}")
	@CsvSource({
			"413, archivo_muy_grande, 413, archivo_muy_grande",
			"413, lado_excedido, 413, lado_excedido",
			"413, pixeles_excedidos, 413, pixeles_excedidos",
			"415, formato_no_admitido, 415, formato_no_admitido",
			"415, imagen_danada, 415, imagen_danada",
			"422, imagen_muy_pequena, 422, imagen_muy_pequena",
			"422, parametro_invalido, 422, parametro_invalido",
			"429, cola_llena, 429, cola_llena",
			"503, gpu_no_disponible, 503, gpu_no_disponible",
			"507, memoria_gpu_insuficiente, 503, gpu_no_disponible",
			"500, error_cuda, 502, error_procesamiento",
			"500, error_interno, 502, error_procesamiento",
			"404, resultado_no_encontrado, 502, error_procesamiento" })
	void procesarTraduceCadaCodigoDelServicio(int estadoServicio, String codigoServicio, int estado, String codigo) {
		responder("/api/procesar", estadoServicio, errorServicio(codigoServicio));

		StepVerifier.create(cliente().procesar(PNG, FormatoImagen.PNG, "ups", Map.of()))
				.expectErrorSatisfies(error -> {
					esError(error, HttpStatus.valueOf(estado), codigo);
					ErrorGpu e = (ErrorGpu) error;
					assertThat(e.codigoServicio()).isEqualTo(codigoServicio);
					assertThat(e.detalleServicio()).isEqualTo("Texto del servicio sobre " + codigoServicio);
					assertThat(e.gpuSolicitudId()).isEqualTo("6c67442aaa9b4838894b1eba38dc9d11");
					// El texto del servicio se conserva aparte y no se propaga a la respuesta.
					assertThat(e.getMessage()).doesNotContain("Texto del servicio");
				})
				.verify();
	}

	@ParameterizedTest(name = "{0} con la cabecera -> id de la cabecera")
	@ValueSource(ints = { 413, 415, 422, 429, 500, 503, 507 })
	void procesarConservaElIdDeLaCabeceraEnCadaErrorDelServicio(int estadoServicio) {
		responderConCabecera("/api/procesar", estadoServicio, "b357f0f9a1c24d3e8f5a6b7c8d9e0f12",
				errorServicio("codigo_nuevo"));

		StepVerifier.create(cliente().procesar(PNG, FormatoImagen.PNG, "ups", Map.of()))
				.expectErrorSatisfies(error -> assertThat(((ErrorGpu) error).gpuSolicitudId())
						.isEqualTo("b357f0f9a1c24d3e8f5a6b7c8d9e0f12"))
				.verify();
	}

	@Test
	void procesarConservaElIdDelCuerpoSiFaltaLaCabecera() {
		responder("/api/procesar", 422, errorServicio("imagen_muy_pequena"));

		StepVerifier.create(cliente().procesar(PNG, FormatoImagen.PNG, "ups", Map.of()))
				.expectErrorSatisfies(error -> assertThat(((ErrorGpu) error).gpuSolicitudId())
						.isEqualTo("6c67442aaa9b4838894b1eba38dc9d11"))
				.verify();
	}

	@Test
	void procesarConservaElIdDeLaCabeceraAunqueElCuerpoSeaIlegible() {
		responderConCabecera("/api/procesar", 500, "b357f0f9a1c24d3e8f5a6b7c8d9e0f12", "Internal Server Error");

		StepVerifier.create(cliente().procesar(PNG, FormatoImagen.PNG, "ups", Map.of()))
				.expectErrorSatisfies(error -> {
					esError(error, HttpStatus.BAD_GATEWAY, "error_procesamiento");
					assertThat(((ErrorGpu) error).gpuSolicitudId()).isEqualTo("b357f0f9a1c24d3e8f5a6b7c8d9e0f12");
				})
				.verify();
	}

	@Test
	void procesarDescartaUnIdQueNoTieneFormatoDeIdentificador() {
		responderConCabecera("/api/procesar", 422, "id con espacios/../x",
				"{\"id\":\"<script>\",\"estado\":\"error\",\"error\":\"imagen_muy_pequena\",\"detalle\":\"d\"}");

		StepVerifier.create(cliente().procesar(PNG, FormatoImagen.PNG, "ups", Map.of()))
				.expectErrorSatisfies(error -> assertThat(((ErrorGpu) error).gpuSolicitudId()).isNull())
				.verify();
	}

	@Test
	void procesarSinIdEnLaRespuestaDeErrorLoDejaNulo() {
		responder("/api/procesar", 503, "application/json", new byte[0]);

		StepVerifier.create(cliente().procesar(PNG, FormatoImagen.PNG, "ups", Map.of()))
				.expectErrorSatisfies(error -> assertThat(((ErrorGpu) error).gpuSolicitudId()).isNull())
				.verify();
	}

	@ParameterizedTest(name = "{0} con {1} -> {2} {3}")
	@CsvSource({
			"429, codigo_nuevo, 429, cola_llena",
			"503, codigo_nuevo, 503, gpu_no_disponible",
			"507, codigo_nuevo, 503, gpu_no_disponible",
			"500, codigo_nuevo, 502, error_procesamiento",
			"413, codigo_nuevo, 502, error_procesamiento",
			"400, codigo_nuevo, 502, error_procesamiento" })
	void procesarConUnCodigoDesconocidoDecideElEstadoHttp(int estadoServicio, String codigoServicio, int estado,
			String codigo) {
		responder("/api/procesar", estadoServicio, errorServicio(codigoServicio));

		StepVerifier.create(cliente().procesar(PNG, FormatoImagen.PNG, "ups", Map.of()))
				.expectErrorSatisfies(error -> esError(error, HttpStatus.valueOf(estado), codigo))
				.verify();
	}

	@ParameterizedTest(name = "{0} con cuerpo ilegible -> {1} {2}")
	@CsvSource({
			"429, 429, cola_llena",
			"503, 503, gpu_no_disponible",
			"507, 503, gpu_no_disponible",
			"500, 502, error_procesamiento" })
	void procesarConUnCuerpoDeErrorIlegibleDecideElEstadoHttp(int estadoServicio, int estado, String codigo) {
		responder("/api/procesar", estadoServicio, "text/plain", "Internal Server Error".getBytes(StandardCharsets.UTF_8));

		StepVerifier.create(cliente().procesar(PNG, FormatoImagen.PNG, "ups", Map.of()))
				.expectErrorSatisfies(error -> {
					esError(error, HttpStatus.valueOf(estado), codigo);
					assertThat(((ErrorGpu) error).codigoServicio()).isNull();
				})
				.verify();
	}

	@Test
	void procesarConUnErrorSinCuerpoDecideElEstadoHttp() {
		responder("/api/procesar", 503, "application/json", new byte[0]);

		StepVerifier.create(cliente().procesar(PNG, FormatoImagen.PNG, "ups", Map.of()))
				.expectErrorSatisfies(error -> esError(error, HttpStatus.SERVICE_UNAVAILABLE, "gpu_no_disponible"))
				.verify();
	}

	@ParameterizedTest
	@ValueSource(strings = { "{}", "{\"id\":\"abc\",\"estado\":\"ok\"}", "{\"id\":\"abc\",\"estado\":\"error\",\"metricas\":{}}",
			"no es json", "[]" })
	void procesarConUnaRespuestaCorrectaPeroIncompletaResponde502(String cuerpo) {
		responder("/api/procesar", 200, cuerpo);

		StepVerifier.create(cliente().procesar(PNG, FormatoImagen.PNG, "ups", Map.of()))
				.expectErrorSatisfies(error -> esError(error, HttpStatus.BAD_GATEWAY, "error_procesamiento"))
				.verify();
	}

	// procesar: fallas de conexión -------------------------------------------------------------

	@Test
	void procesarConLaConexionRechazadaResponde503() {
		ClienteGpu cliente = cliente();
		servidor.start();
		servidor.stop(0);

		StepVerifier.create(cliente.procesar(PNG, FormatoImagen.PNG, "ups", Map.of()))
				.expectErrorSatisfies(error -> {
					esError(error, HttpStatus.SERVICE_UNAVAILABLE, "gpu_no_disponible");
					assertThat(((ErrorGpu) error).codigoServicio()).isNull();
					assertThat(((ErrorGpu) error).gpuSolicitudId()).isNull();
				})
				.verify();
	}

	@Test
	void procesarConElTiempoAgotadoResponde504() {
		responderTarde("/api/procesar");

		StepVerifier.create(cliente(Duration.ofSeconds(2), Duration.ofMillis(300), Duration.ofSeconds(5))
				.procesar(PNG, FormatoImagen.PNG, "ups", Map.of()))
				.expectErrorSatisfies(error -> {
					esError(error, HttpStatus.GATEWAY_TIMEOUT, "tiempo_agotado");
					assertThat(((ErrorGpu) error).gpuSolicitudId()).isNull();
				})
				.verify();
	}

	// descargarResultado -----------------------------------------------------------------------

	@Test
	void descargarUnResultadoQueFallaNoConservaElIdDeLaDescarga() {
		// La descarga es otra solicitud para el servicio: su id no identifica el procesamiento.
		responderConCabecera("/api/resultados/0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f", 404, "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
				errorServicio("resultado_no_encontrado"));

		StepVerifier.create(cliente().descargarResultado("0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f"))
				.expectErrorSatisfies(error -> {
					esError(error, HttpStatus.BAD_GATEWAY, "error_procesamiento");
					assertThat(((ErrorGpu) error).gpuSolicitudId()).isNull();
				})
				.verify();
	}

	@Test
	void descargarDevuelveLosBytesDelResultado() {
		byte[] jpeg = { (byte) 0xFF, (byte) 0xD8, (byte) 0xFF, (byte) 0xE0, 9, 8, 7 };
		responder("/api/resultados/", 200, "image/jpeg", jpeg);

		StepVerifier.create(cliente().descargarResultado("0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f"))
				.assertNext(bytes -> assertThat(bytes).isEqualTo(jpeg))
				.verifyComplete();

		assertThat(ultima.get().metodo()).isEqualTo("GET");
		assertThat(ultima.get().ruta()).isEqualTo("/api/resultados/0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f");
	}

	@Test
	void descargarUnResultadoQueYaNoExisteResponde502() {
		responder("/api/resultados/", 404, errorServicio("resultado_no_encontrado"));

		StepVerifier.create(cliente().descargarResultado("0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f"))
				.expectErrorSatisfies(error -> {
					esError(error, HttpStatus.BAD_GATEWAY, "error_procesamiento");
					assertThat(((ErrorGpu) error).codigoServicio()).isEqualTo("resultado_no_encontrado");
				})
				.verify();
	}

	@ParameterizedTest
	@CsvSource({ "500, error_interno, 502, error_procesamiento", "503, gpu_no_disponible, 503, gpu_no_disponible" })
	void descargarTraduceLosErroresDelServicio(int estadoServicio, String codigoServicio, int estado, String codigo) {
		responder("/api/resultados/", estadoServicio, errorServicio(codigoServicio));

		StepVerifier.create(cliente().descargarResultado("0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f"))
				.expectErrorSatisfies(error -> esError(error, HttpStatus.valueOf(estado), codigo))
				.verify();
	}

	@Test
	void descargarUnResultadoVacioResponde502() {
		responder("/api/resultados/", 200, "image/jpeg", new byte[0]);

		StepVerifier.create(cliente().descargarResultado("0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f"))
				.expectErrorSatisfies(error -> esError(error, HttpStatus.BAD_GATEWAY, "error_procesamiento"))
				.verify();
	}

	@ParameterizedTest
	@ValueSource(strings = { "../salud", "a/b", "a b", "a?x=1", "", "%2e%2e" })
	void descargarRechazaIdentificadoresQueAlteranLaRuta(String id) {
		responder("/", 200, "image/jpeg", new byte[] { 1 });

		StepVerifier.create(cliente().descargarResultado(id))
				.expectErrorSatisfies(error -> esError(error, HttpStatus.BAD_GATEWAY, "error_procesamiento"))
				.verify();
		assertThat(peticiones.get()).isZero();
	}

	@Test
	void descargarConLaConexionRechazadaResponde503() {
		ClienteGpu cliente = cliente();
		servidor.start();
		servidor.stop(0);

		StepVerifier.create(cliente.descargarResultado("0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f"))
				.expectErrorSatisfies(error -> esError(error, HttpStatus.SERVICE_UNAVAILABLE, "gpu_no_disponible"))
				.verify();
	}

	@Test
	void descargarConElTiempoAgotadoResponde504() {
		responderTarde("/api/resultados/");

		StepVerifier.create(cliente(Duration.ofSeconds(2), Duration.ofSeconds(5), Duration.ofMillis(300))
				.descargarResultado("0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f"))
				.expectErrorSatisfies(error -> esError(error, HttpStatus.GATEWAY_TIMEOUT, "tiempo_agotado"))
				.verify();
	}
}
