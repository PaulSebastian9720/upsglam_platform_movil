package ups.psn.jcr.procesamientos;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.reactive.server.SecurityMockServerConfigurers.mockJwt;

import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webflux.test.autoconfigure.WebFluxTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.security.oauth2.jwt.ReactiveJwtDecoder;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.reactive.server.WebTestClient;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.comun.EscritorProblemas;
import ups.psn.jcr.comun.ManejadorErrores;
import ups.psn.jcr.comun.Pagina;
import ups.psn.jcr.config.JacksonConfig;
import ups.psn.jcr.config.SeguridadConfig;
import ups.psn.jcr.procesamientos.dto.FotoRespuesta;
import ups.psn.jcr.procesamientos.dto.KernelRespuesta;
import ups.psn.jcr.procesamientos.dto.MetricasProcesamientoRespuesta;
import ups.psn.jcr.procesamientos.dto.ProcesamientoDeFotoRespuesta;

/** Rutas {@code GET /historial/fotos} y {@code GET /procesamientos/{id}/foto}. */
@WebFluxTest(HistorialController.class)
@Import({ SeguridadConfig.class, EscritorProblemas.class, ManejadorErrores.class, JacksonConfig.class })
class HistorialFotosControllerTest {

	private static final String YO = "11111111-1111-4111-8111-111111111111";
	private static final String PROCESAMIENTO = "33333333-3333-4333-8333-333333333333";
	private static final String OTRO = "44444444-4444-4444-8444-444444444444";
	private static final String PUBLICACION = "55555555-5555-4555-8555-555555555555";
	private static final String ORIGINAL = "originales/" + YO + "/" + PROCESAMIENTO + ".png";
	private static final Instant CREADO = Instant.parse("2026-11-25T15:04:05Z");

	@Autowired
	WebTestClient cliente;

	@MockitoBean
	ReactiveJwtDecoder decodificador;

	@MockitoBean
	HistorialService servicio;

	private WebTestClient conSesion() {
		// El tiempo de espera por defecto (5 s) se agota con la máquina cargada.
		return cliente.mutate().responseTimeout(Duration.ofSeconds(30)).build()
				.mutateWith(mockJwt().jwt(jwt -> jwt.subject(YO)));
	}

	private static ProcesamientoDeFotoRespuesta sinFicha(String id, String filtro, String publicacion) {
		return new ProcesamientoDeFotoRespuesta(id, filtro, Map.of("nivel", "medio"), "lista",
				"https://firma/resultado", "resultados/" + YO + "/" + id + ".jpg", publicacion, CREADO, null, null);
	}

	private static MetricasProcesamientoRespuesta ficha() {
		return new MetricasProcesamientoRespuesta("0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f", 1920, 1280, 4915200L, 4.46, 3.3,
				3.2, 94.8, 410.2, Map.of("decodificacion", 46.3, "cola", 0.1, "gpu", 37.2, "codificacion", 11.0,
						"total", 94.8),
				List.of(new KernelRespuesta(1, "sobel", List.of(16, 16), List.of(120, 80), 2457600L, 1.1),
						new KernelRespuesta(2, "colorear_ups", List.of(16, 16), List.of(120, 80), 2457600L, 3.36)));
	}

	private static ProcesamientoDeFotoRespuesta fallo() {
		return new ProcesamientoDeFotoRespuesta(OTRO, "sobel", Map.of("direccion", "ambas"), "fallo", null, null, null,
				CREADO, "imagen_muy_pequena", new MetricasProcesamientoRespuesta(null, null, null, null, null, null,
						null, null, null, null, List.of()));
	}

	// GET /historial/fotos ------------------------------------------------------------------

	@Test
	void lasFotosResponden200ConLaFormaPaginadaYSusProcesamientos() {
		when(servicio.fotos(any(), any(), any())).thenReturn(Mono.just(new Pagina<>(List.of(
				new FotoRespuesta(ORIGINAL, "https://firma/original", CREADO,
						List.of(sinFicha(PROCESAMIENTO, "ups", PUBLICACION), sinFicha(OTRO, "media", null)))),
				"Y3Vyc29y", true)));

		conSesion().get().uri("/historial/fotos?limite=1")
				.exchange()
				.expectStatus().isOk()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_JSON)
				.expectBody()
				.jsonPath("$.siguienteCursor").isEqualTo("Y3Vyc29y")
				.jsonPath("$.hayMas").isEqualTo(true)
				.jsonPath("$.elementos.length()").isEqualTo(1)
				.jsonPath("$.elementos[0].originalClave").isEqualTo(ORIGINAL)
				.jsonPath("$.elementos[0].originalUrl").isEqualTo("https://firma/original")
				.jsonPath("$.elementos[0].creado").isEqualTo("2026-11-25T15:04:05Z")
				.jsonPath("$.elementos[0].procesamientos.length()").isEqualTo(2)
				.jsonPath("$.elementos[0].procesamientos[0].id").isEqualTo(PROCESAMIENTO)
				.jsonPath("$.elementos[0].procesamientos[0].filtro").isEqualTo("ups")
				.jsonPath("$.elementos[0].procesamientos[0].parametros.nivel").isEqualTo("medio")
				.jsonPath("$.elementos[0].procesamientos[0].estado").isEqualTo("lista")
				.jsonPath("$.elementos[0].procesamientos[0].resultadoUrl").isEqualTo("https://firma/resultado")
				.jsonPath("$.elementos[0].procesamientos[0].publicacionId").isEqualTo(PUBLICACION)
				.jsonPath("$.elementos[0].procesamientos[0].creado").isEqualTo("2026-11-25T15:04:05Z")
				// La lista no lleva la ficha técnica ni el error de los procesamientos que no fallaron.
				.jsonPath("$.elementos[0].procesamientos[0].metricas").doesNotExist()
				.jsonPath("$.elementos[0].procesamientos[0].error").doesNotExist();
	}

	@Test
	void elPublicacionIdDeUnProcesamientoSinPublicarEsNullYNoSeOmite() {
		when(servicio.fotos(any(), any(), any())).thenReturn(Mono.just(new Pagina<>(List.of(
				new FotoRespuesta(ORIGINAL, "https://firma/original", CREADO, List.of(sinFicha(OTRO, "media", null)))),
				null, false)));

		String cuerpo = conSesion().get().uri("/historial/fotos").exchange().expectStatus().isOk()
				.expectBody(String.class).returnResult().getResponseBody();

		assertThat(cuerpo).contains("\"publicacionId\":null");
	}

	@Test
	void lasFotosUsanElUsuarioDelTokenYPasanLimiteYCursorComoTexto() {
		when(servicio.fotos(any(), any(), any())).thenReturn(Mono.just(new Pagina<>(List.of(), null, false)));

		conSesion().get().uri("/historial/fotos?limite=1&cursor=abc")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.elementos.length()").isEqualTo(0)
				.jsonPath("$.hayMas").isEqualTo(false);

		verify(servicio).fotos(UUID.fromString(YO), "1", "abc");
	}

	@Test
	void sinParametrosLasFotosRecibenNulos() {
		when(servicio.fotos(any(), any(), any())).thenReturn(Mono.just(new Pagina<>(List.of(), null, false)));

		conSesion().get().uri("/historial/fotos").exchange().expectStatus().isOk();

		verify(servicio).fotos(UUID.fromString(YO), null, null);
	}

	@Test
	void unLimiteInvalidoEnLasFotosResponde422ConElCampo() {
		when(servicio.fotos(any(), eq("0"), any())).thenReturn(Mono.error(new ErrorApi(
				HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "El límite debe ser un entero entre 1 y 50", "limite")));

		conSesion().get().uri("/historial/fotos?limite=0")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("campo_invalido")
				.jsonPath("$.campo").isEqualTo("limite");
	}

	@Test
	void lasFotosSinTokenResponden401() {
		cliente.get().uri("/historial/fotos")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_autenticado");
		verifyNoInteractions(servicio);
	}

	@Test
	void lasFotosNoAceptanOtrosMetodos() {
		conSesion().post().uri("/historial/fotos")
				.exchange()
				.expectStatus().isEqualTo(405)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("metodo_no_permitido");
		verifyNoInteractions(servicio);
	}

	// GET /procesamientos/{id}/foto ---------------------------------------------------------

	@Test
	void laFotoResponde200ConLaFichaTecnicaDeCadaProcesamiento() {
		var conFicha = new ProcesamientoDeFotoRespuesta(PROCESAMIENTO, "ups", Map.of("nivel", "medio"), "lista",
				"https://firma/resultado", "resultados/" + YO + "/" + PROCESAMIENTO + ".jpg", PUBLICACION, CREADO,
				null, ficha());
		when(servicio.foto(any(), any())).thenReturn(Mono.just(
				new FotoRespuesta(ORIGINAL, "https://firma/original", CREADO, List.of(conFicha, fallo()))));

		conSesion().get().uri("/procesamientos/" + OTRO + "/foto")
				.exchange()
				.expectStatus().isOk()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_JSON)
				.expectBody()
				.jsonPath("$.originalClave").isEqualTo(ORIGINAL)
				.jsonPath("$.originalUrl").isEqualTo("https://firma/original")
				.jsonPath("$.procesamientos.length()").isEqualTo(2)
				.jsonPath("$.procesamientos[0].publicacionId").isEqualTo(PUBLICACION)
				.jsonPath("$.procesamientos[0].metricas.gpuSolicitudId").isEqualTo("0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f")
				.jsonPath("$.procesamientos[0].metricas.ancho").isEqualTo(1920)
				.jsonPath("$.procesamientos[0].metricas.alto").isEqualTo(1280)
				.jsonPath("$.procesamientos[0].metricas.hilosLanzados").isEqualTo(4915200)
				.jsonPath("$.procesamientos[0].metricas.msKernel").isEqualTo(4.46)
				.jsonPath("$.procesamientos[0].metricas.msCpuGpu").isEqualTo(3.3)
				.jsonPath("$.procesamientos[0].metricas.msGpuCpu").isEqualTo(3.2)
				.jsonPath("$.procesamientos[0].metricas.msTotalServicio").isEqualTo(94.8)
				.jsonPath("$.procesamientos[0].metricas.msTotalApi").isEqualTo(410.2)
				.jsonPath("$.procesamientos[0].metricas.tiemposServicio.decodificacion").isEqualTo(46.3)
				.jsonPath("$.procesamientos[0].metricas.kernels.length()").isEqualTo(2)
				.jsonPath("$.procesamientos[0].metricas.kernels[1].kernel").isEqualTo("colorear_ups")
				.jsonPath("$.procesamientos[0].metricas.kernels[1].bloque[0]").isEqualTo(16)
				.jsonPath("$.procesamientos[0].metricas.kernels[1].grid[1]").isEqualTo(80)
				.jsonPath("$.procesamientos[0].metricas.kernels[1].hilos").isEqualTo(2457600)
				.jsonPath("$.procesamientos[0].metricas.kernels[1].ms").isEqualTo(3.36);

		verify(servicio).foto(UUID.fromString(YO), OTRO);
	}

	@Test
	void unFalloAntesDeLaGpuTieneLaFichaConCamposNulosYKernelsVacios() {
		when(servicio.foto(any(), any())).thenReturn(Mono.just(
				new FotoRespuesta(ORIGINAL, "https://firma/original", CREADO, List.of(fallo()))));

		conSesion().get().uri("/procesamientos/" + OTRO + "/foto")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.procesamientos[0].estado").isEqualTo("fallo")
				.jsonPath("$.procesamientos[0].error").isEqualTo("imagen_muy_pequena")
				.jsonPath("$.procesamientos[0].resultadoUrl").value(valor -> assertThat(valor).isNull())
				.jsonPath("$.procesamientos[0].publicacionId").value(valor -> assertThat(valor).isNull())
				.jsonPath("$.procesamientos[0].metricas.hilosLanzados").value(valor -> assertThat(valor).isNull())
				.jsonPath("$.procesamientos[0].metricas.tiemposServicio").value(valor -> assertThat(valor).isNull())
				.jsonPath("$.procesamientos[0].metricas.kernels.length()").isEqualTo(0);
	}

	@Test
	void laFotoDeUnProcesamientoAjenoOInexistenteResponde404() {
		when(servicio.foto(any(), any())).thenReturn(Mono.error(
				new ErrorApi(HttpStatus.NOT_FOUND, "no_encontrado", "El procesamiento no existe")));

		conSesion().get().uri("/procesamientos/" + OTRO + "/foto")
				.exchange()
				.expectStatus().isNotFound()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_encontrado");
	}

	@Test
	void laFotoSinTokenResponde401() {
		cliente.get().uri("/procesamientos/" + OTRO + "/foto")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_autenticado");
		verifyNoInteractions(servicio);
	}

	@Test
	void laFotoNoAceptaOtrosMetodos() {
		conSesion().delete().uri("/procesamientos/" + OTRO + "/foto")
				.exchange()
				.expectStatus().isEqualTo(405)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("metodo_no_permitido");
		verifyNoInteractions(servicio);
	}
}
