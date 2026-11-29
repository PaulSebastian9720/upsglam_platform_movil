package ups.psn.jcr.procesamientos;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.reactive.server.SecurityMockServerConfigurers.mockJwt;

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
import ups.psn.jcr.procesamientos.dto.KernelRespuesta;
import ups.psn.jcr.procesamientos.dto.MetricasRespuesta;
import ups.psn.jcr.procesamientos.dto.ProcesamientoRespuesta;

@WebFluxTest(HistorialController.class)
@Import({ SeguridadConfig.class, EscritorProblemas.class, ManejadorErrores.class, JacksonConfig.class })
class HistorialControllerTest {

	private static final String YO = "11111111-1111-4111-8111-111111111111";
	private static final String PROCESAMIENTO = "33333333-3333-4333-8333-333333333333";

	@Autowired
	WebTestClient cliente;

	@MockitoBean
	ReactiveJwtDecoder decodificador;

	@MockitoBean
	HistorialService servicio;

	private WebTestClient conSesion() {
		return cliente.mutateWith(mockJwt().jwt(jwt -> jwt.subject(YO)));
	}

	private static ProcesamientoRespuesta lista() {
		return new ProcesamientoRespuesta(PROCESAMIENTO, "media", Map.of("nivel", "medio"), "lista",
				"https://firma/original", "originales/" + YO + "/" + PROCESAMIENTO + ".webp",
				"https://firma/resultado", "resultados/" + YO + "/" + PROCESAMIENTO + ".jpg",
				Instant.parse("2026-11-25T15:04:05Z"));
	}

	private static ProcesamientoRespuesta fallo() {
		return new ProcesamientoRespuesta(PROCESAMIENTO, "sobel", Map.of("direccion", "ambas"), "fallo",
				"https://firma/original", "originales/" + YO + "/" + PROCESAMIENTO + ".png", null, null,
				Instant.parse("2026-11-25T15:04:05Z"), null, "imagen_muy_pequena");
	}

	private static Mono<?> noEncontrado() {
		return Mono.error(new ErrorApi(HttpStatus.NOT_FOUND, "no_encontrado", "El procesamiento no existe"));
	}

	// GET /historial ------------------------------------------------------------------------

	@Test
	void elHistorialResponde200ConLaFormaPaginada() {
		when(servicio.historial(any(), any(), any())).thenReturn(Mono.just(new Pagina<>(
				List.of(lista(), fallo()), "Y3Vyc29y", true)));

		conSesion().get().uri("/historial?limite=2")
				.exchange()
				.expectStatus().isOk()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_JSON)
				.expectBody()
				.jsonPath("$.elementos.length()").isEqualTo(2)
				.jsonPath("$.siguienteCursor").isEqualTo("Y3Vyc29y")
				.jsonPath("$.hayMas").isEqualTo(true)
				.jsonPath("$.elementos[0].estado").isEqualTo("lista")
				.jsonPath("$.elementos[0].resultadoUrl").isEqualTo("https://firma/resultado")
				.jsonPath("$.elementos[0].error").doesNotExist()
				.jsonPath("$.elementos[1].estado").isEqualTo("fallo")
				.jsonPath("$.elementos[1].error").isEqualTo("imagen_muy_pequena")
				.jsonPath("$.elementos[1].resultadoUrl").value(valor -> org.assertj.core.api.Assertions.assertThat(valor).isNull())
				.jsonPath("$.elementos[1].resultadoClave").value(valor -> org.assertj.core.api.Assertions.assertThat(valor).isNull());
	}

	@Test
	void elHistorialUsaElUsuarioDelTokenYPasaLimiteYCursorComoTexto() {
		when(servicio.historial(any(), any(), any())).thenReturn(Mono.just(new Pagina<>(List.of(), null, false)));

		conSesion().get().uri("/historial?limite=1&cursor=abc")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.elementos.length()").isEqualTo(0)
				.jsonPath("$.hayMas").isEqualTo(false);

		verify(servicio).historial(UUID.fromString(YO), "1", "abc");
	}

	@Test
	void sinParametrosElServicioRecibeNulos() {
		when(servicio.historial(any(), any(), any())).thenReturn(Mono.just(new Pagina<>(List.of(), null, false)));

		conSesion().get().uri("/historial").exchange().expectStatus().isOk();

		verify(servicio).historial(UUID.fromString(YO), null, null);
	}

	@Test
	void unLimiteInvalidoResponde422ConElCampo() {
		when(servicio.historial(any(), eq("0"), isNull())).thenReturn(Mono.error(new ErrorApi(
				HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "El límite debe ser un entero entre 1 y 50", "limite")));

		conSesion().get().uri("/historial?limite=0")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("campo_invalido")
				.jsonPath("$.campo").isEqualTo("limite");
	}

	@Test
	void elHistorialSinTokenResponde401() {
		cliente.get().uri("/historial")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_autenticado");
		verifyNoInteractions(servicio);
	}

	@Test
	void elHistorialNoAceptaOtrosMetodos() {
		conSesion().post().uri("/historial")
				.exchange()
				.expectStatus().isEqualTo(405)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("metodo_no_permitido");
		verifyNoInteractions(servicio);
	}

	// GET /procesamientos/{id} --------------------------------------------------------------

	@Test
	void elDetalleResponde200ConElEsquemaDelProcesamiento() {
		when(servicio.detalle(any(), any())).thenReturn(Mono.just(lista()));

		conSesion().get().uri("/procesamientos/" + PROCESAMIENTO)
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.id").isEqualTo(PROCESAMIENTO)
				.jsonPath("$.estado").isEqualTo("lista")
				.jsonPath("$.parametros.nivel").isEqualTo("medio")
				.jsonPath("$.originalUrl").isEqualTo("https://firma/original")
				.jsonPath("$.resultadoClave").isEqualTo("resultados/" + YO + "/" + PROCESAMIENTO + ".jpg")
				.jsonPath("$.creado").isEqualTo("2026-11-25T15:04:05Z");
		verify(servicio).detalle(UUID.fromString(YO), PROCESAMIENTO);
	}

	@Test
	void elDetalleDeUnFalloIncluyeElError() {
		when(servicio.detalle(any(), any())).thenReturn(Mono.just(fallo()));

		conSesion().get().uri("/procesamientos/" + PROCESAMIENTO)
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.estado").isEqualTo("fallo")
				.jsonPath("$.error").isEqualTo("imagen_muy_pequena")
				.jsonPath("$.resultadoUrl").value(valor -> org.assertj.core.api.Assertions.assertThat(valor).isNull());
	}

	@Test
	void elDetalleDeUnoAjenoOInexistenteResponde404() {
		when(servicio.detalle(any(), any())).thenReturn(noEncontrado().cast(ProcesamientoRespuesta.class));

		conSesion().get().uri("/procesamientos/" + PROCESAMIENTO)
				.exchange()
				.expectStatus().isNotFound()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_encontrado");
	}

	@Test
	void elDetalleSinTokenResponde401() {
		cliente.get().uri("/procesamientos/" + PROCESAMIENTO)
				.exchange()
				.expectStatus().isUnauthorized();
		verifyNoInteractions(servicio);
	}

	// GET /procesamientos/{id}/metricas -----------------------------------------------------

	@Test
	void lasMetricasResponden200ConLosKernels() {
		when(servicio.metricas(any(), any())).thenReturn(Mono.just(new MetricasRespuesta(PROCESAMIENTO,
				"0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f", "laplaciano", "lista", 1920, 1280, 4915200L, 4.46, 3.3, 3.2, 94.8,
				410.2, Map.of("total", 94.8),
				List.of(new KernelRespuesta(1, "convolucion_gris", List.of(16, 16), List.of(120, 80), 2457600L, 1.1),
						new KernelRespuesta(2, "convolucion_gris", List.of(16, 16), List.of(120, 80), 2457600L, 3.36)))));

		conSesion().get().uri("/procesamientos/" + PROCESAMIENTO + "/metricas")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.procesamientoId").isEqualTo(PROCESAMIENTO)
				.jsonPath("$.gpuSolicitudId").isEqualTo("0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f")
				.jsonPath("$.hilosLanzados").isEqualTo(4915200)
				.jsonPath("$.msTotalApi").isEqualTo(410.2)
				.jsonPath("$.tiemposServicio.total").isEqualTo(94.8)
				.jsonPath("$.kernels.length()").isEqualTo(2)
				.jsonPath("$.kernels[0].orden").isEqualTo(1)
				.jsonPath("$.kernels[0].bloque[1]").isEqualTo(16)
				.jsonPath("$.kernels[1].grid[0]").isEqualTo(120)
				.jsonPath("$.kernels[1].ms").isEqualTo(3.36);
		verify(servicio).metricas(UUID.fromString(YO), PROCESAMIENTO);
	}

	@Test
	void lasMetricasDeUnFalloPrevioALaGpuTienenCamposNulosYKernelsVacios() {
		when(servicio.metricas(any(), any())).thenReturn(Mono.just(new MetricasRespuesta(PROCESAMIENTO, null, "media",
				"fallo", null, null, null, null, null, null, null, null, null, List.of())));

		conSesion().get().uri("/procesamientos/" + PROCESAMIENTO + "/metricas")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.estado").isEqualTo("fallo")
				.jsonPath("$.hilosLanzados").value(valor -> org.assertj.core.api.Assertions.assertThat(valor).isNull())
				.jsonPath("$.msKernel").value(valor -> org.assertj.core.api.Assertions.assertThat(valor).isNull())
				.jsonPath("$.msTotalApi").value(valor -> org.assertj.core.api.Assertions.assertThat(valor).isNull())
				.jsonPath("$.tiemposServicio").value(valor -> org.assertj.core.api.Assertions.assertThat(valor).isNull())
				.jsonPath("$.kernels.length()").isEqualTo(0);
	}

	@Test
	void lasMetricasDeUnoAjenoResponden404() {
		when(servicio.metricas(any(), any())).thenReturn(noEncontrado().cast(MetricasRespuesta.class));

		conSesion().get().uri("/procesamientos/" + PROCESAMIENTO + "/metricas")
				.exchange()
				.expectStatus().isNotFound()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_encontrado");
	}

	@Test
	void lasMetricasSinTokenResponden401() {
		cliente.get().uri("/procesamientos/" + PROCESAMIENTO + "/metricas")
				.exchange()
				.expectStatus().isUnauthorized();
		verifyNoInteractions(servicio);
	}

	// DELETE /procesamientos/{id} -----------------------------------------------------------

	@Test
	void eliminarResponde204SinCuerpo() {
		when(servicio.eliminar(any(), any())).thenReturn(Mono.empty());

		conSesion().delete().uri("/procesamientos/" + PROCESAMIENTO)
				.exchange()
				.expectStatus().isNoContent()
				.expectBody().isEmpty();
		verify(servicio).eliminar(UUID.fromString(YO), PROCESAMIENTO);
	}

	@Test
	void eliminarUnoAjenoOInexistenteResponde404() {
		when(servicio.eliminar(any(), any())).thenReturn(noEncontrado().cast(Void.class));

		conSesion().delete().uri("/procesamientos/" + PROCESAMIENTO)
				.exchange()
				.expectStatus().isNotFound()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_encontrado");
	}

	@Test
	void eliminarUnoEnCursoResponde409() {
		when(servicio.eliminar(any(), any())).thenReturn(Mono.error(new ErrorApi(HttpStatus.CONFLICT,
				"procesamiento_en_curso", "El procesamiento sigue en curso; puede eliminarse cuando termine")));

		conSesion().delete().uri("/procesamientos/" + PROCESAMIENTO)
				.exchange()
				.expectStatus().isEqualTo(409)
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("procesamiento_en_curso");
	}

	@Test
	void eliminarSinTokenResponde401() {
		cliente.delete().uri("/procesamientos/" + PROCESAMIENTO)
				.exchange()
				.expectStatus().isUnauthorized();
		verifyNoInteractions(servicio);
	}

	@Test
	void unMetodoNoPermitidoEnElProcesamientoResponde405() {
		conSesion().put().uri("/procesamientos/" + PROCESAMIENTO)
				.exchange()
				.expectStatus().isEqualTo(405)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("metodo_no_permitido");
		verifyNoInteractions(servicio);
	}
}
