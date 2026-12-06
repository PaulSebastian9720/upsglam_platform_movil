package ups.psn.jcr.procesamientos;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.reactive.server.SecurityMockServerConfigurers.mockJwt;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;

import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webflux.test.autoconfigure.WebFluxTest;
import org.springframework.context.annotation.Import;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.client.MultipartBodyBuilder;
import org.springframework.security.oauth2.jwt.ReactiveJwtDecoder;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.reactive.server.WebTestClient;
import org.springframework.web.reactive.function.BodyInserters;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.comun.EscritorProblemas;
import ups.psn.jcr.comun.ManejadorErrores;
import ups.psn.jcr.config.JacksonConfig;
import ups.psn.jcr.config.SeguridadConfig;
import ups.psn.jcr.procesamientos.dto.ProcesamientoRespuesta;

@WebFluxTest(ProcesamientosController.class)
@Import({ SeguridadConfig.class, EscritorProblemas.class, ManejadorErrores.class, JacksonConfig.class })
class ProcesamientosControllerTest {

	private static final String YO = "11111111-1111-4111-8111-111111111111";
	private static final String PROCESAMIENTO = "33333333-3333-4333-8333-333333333333";
	private static final byte[] WEBP = { 'R', 'I', 'F', 'F', 1, 2, 3, 4, 'W', 'E', 'B', 'P', 9, 9 };

	@Autowired
	WebTestClient cliente;

	@MockitoBean
	ReactiveJwtDecoder decodificador;

	@MockitoBean
	ProcesamientosService servicio;

	private WebTestClient conSesion() {
		// El tiempo de espera por defecto (5 s) se agota con la máquina cargada.
		return cliente.mutate().responseTimeout(Duration.ofSeconds(30)).build()
				.mutateWith(mockJwt().jwt(jwt -> jwt.subject(YO)));
	}

	private static ProcesamientoRespuesta respuesta() {
		return new ProcesamientoRespuesta(PROCESAMIENTO, "media", Map.of("nivel", "medio"), "lista",
				"https://firma/original", "originales/" + YO + "/" + PROCESAMIENTO + ".webp",
				"https://firma/resultado", "resultados/" + YO + "/" + PROCESAMIENTO + ".jpg",
				Instant.parse("2026-11-25T15:04:05Z"));
	}

	private static ResultadoProcesamiento nuevo() {
		return new ResultadoProcesamiento(respuesta(), false);
	}

	private static MultipartBodyBuilder formulario(byte[] imagen, String... campos) {
		MultipartBodyBuilder cuerpo = new MultipartBodyBuilder();
		if (imagen != null) {
			cuerpo.part("imagen", new ByteArrayResource(imagen) {
				@Override
				public String getFilename() {
					return "foto.webp";
				}
			}).contentType(MediaType.parseMediaType("image/webp"));
		}
		for (int i = 0; i < campos.length; i += 2) {
			cuerpo.part(campos[i], campos[i + 1]);
		}
		return cuerpo;
	}

	private WebTestClient.ResponseSpec enviar(MultipartBodyBuilder cuerpo) {
		return conSesion().post().uri("/procesamientos")
				.contentType(MediaType.MULTIPART_FORM_DATA)
				.body(BodyInserters.fromMultipartData(cuerpo.build()))
				.exchange();
	}

	@Test
	void unaImagenValidaResponde201ConElEsquemaDelProcesamiento() {
		when(servicio.atender(any(), any(), any(), anyLong())).thenReturn(Mono.just(nuevo()));

		enviar(formulario(WEBP, "filtro", "media", "nivel", "medio"))
				.expectStatus().isCreated()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_JSON)
				.expectBody()
				.jsonPath("$.id").isEqualTo(PROCESAMIENTO)
				.jsonPath("$.filtro").isEqualTo("media")
				.jsonPath("$.parametros.nivel").isEqualTo("medio")
				.jsonPath("$.estado").isEqualTo("lista")
				.jsonPath("$.originalUrl").isEqualTo("https://firma/original")
				.jsonPath("$.originalClave").isEqualTo("originales/" + YO + "/" + PROCESAMIENTO + ".webp")
				.jsonPath("$.resultadoUrl").isEqualTo("https://firma/resultado")
				.jsonPath("$.resultadoClave").isEqualTo("resultados/" + YO + "/" + PROCESAMIENTO + ".jpg")
				.jsonPath("$.creado").isEqualTo("2026-11-25T15:04:05Z");
	}

	@Test
	void entregaAlServicioElUsuarioDelTokenLaImagenYLosCampos() {
		when(servicio.atender(any(), any(), any(), anyLong())).thenReturn(Mono.just(nuevo()));

		// El filtro llega antes que la imagen: el orden de las partes no importa.
		MultipartBodyBuilder cuerpo = formulario(null, "filtro", "nitidez", "intensidad", "1.5");
		cuerpo.part("imagen", new ByteArrayResource(WEBP) {
			@Override
			public String getFilename() {
				return "foto.webp";
			}
		});
		enviar(cuerpo)
				.expectStatus().isCreated();

		@SuppressWarnings("unchecked")
		ArgumentCaptor<Map<String, String>> campos = ArgumentCaptor.forClass(Map.class);
		ArgumentCaptor<byte[]> imagen = ArgumentCaptor.forClass(byte[].class);
		verify(servicio).atender(eq(UUID.fromString(YO)), imagen.capture(), campos.capture(), anyLong());
		org.assertj.core.api.Assertions.assertThat(imagen.getValue()).isEqualTo(WEBP);
		org.assertj.core.api.Assertions.assertThat(campos.getValue())
				.containsEntry("filtro", "nitidez").containsEntry("intensidad", "1.5").doesNotContainKey("imagen");
	}

	@Test
	void sinTokenResponde401() {
		cliente.post().uri("/procesamientos")
				.contentType(MediaType.MULTIPART_FORM_DATA)
				.body(BodyInserters.fromMultipartData(formulario(WEBP, "filtro", "media").build()))
				.exchange()
				.expectStatus().isUnauthorized()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_autenticado");
		verifyNoInteractions(servicio);
	}

	@Test
	void sinLaParteImagenElServicioRecibeNuloYDecideElError() {
		when(servicio.atender(any(), any(), any(), anyLong())).thenReturn(Mono.error(new ErrorApi(
				HttpStatus.BAD_REQUEST, "cuerpo_invalido", "Falta la parte «imagen» o «originalDe»")));

		enviar(formulario(null, "filtro", "media"))
				.expectStatus().isBadRequest()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("cuerpo_invalido");
		ArgumentCaptor<byte[]> imagen = ArgumentCaptor.forClass(byte[].class);
		verify(servicio).atender(eq(UUID.fromString(YO)), imagen.capture(), any(), anyLong());
		org.assertj.core.api.Assertions.assertThat(imagen.getValue()).isNull();
	}

	@Test
	void conOriginalDeSinImagenEntregaAlServicioElCampoYResponde201() {
		when(servicio.atender(any(), any(), any(), anyLong())).thenReturn(Mono.just(nuevo()));

		enviar(formulario(null, "filtro", "cromatica", "originalDe", PROCESAMIENTO, "variante", "vertical"))
				.expectStatus().isCreated()
				.expectBody()
				.jsonPath("$.id").isEqualTo(PROCESAMIENTO);

		@SuppressWarnings("unchecked")
		ArgumentCaptor<Map<String, String>> campos = ArgumentCaptor.forClass(Map.class);
		ArgumentCaptor<byte[]> imagen = ArgumentCaptor.forClass(byte[].class);
		verify(servicio).atender(eq(UUID.fromString(YO)), imagen.capture(), campos.capture(), anyLong());
		org.assertj.core.api.Assertions.assertThat(imagen.getValue()).isNull();
		org.assertj.core.api.Assertions.assertThat(campos.getValue())
				.containsEntry("originalDe", PROCESAMIENTO).containsEntry("filtro", "cromatica")
				.containsEntry("variante", "vertical");
	}

	@Test
	void unProcesamientoQueYaExistiaResponde200ConElMismoEsquema() {
		when(servicio.atender(any(), any(), any(), anyLong()))
				.thenReturn(Mono.just(new ResultadoProcesamiento(respuesta(), true)));

		enviar(formulario(null, "filtro", "media", "originalDe", PROCESAMIENTO))
				.expectStatus().isOk()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_JSON)
				.expectBody()
				.jsonPath("$.id").isEqualTo(PROCESAMIENTO)
				.jsonPath("$.estado").isEqualTo("lista")
				.jsonPath("$.originalClave").isEqualTo("originales/" + YO + "/" + PROCESAMIENTO + ".webp")
				.jsonPath("$.resultadoUrl").isEqualTo("https://firma/resultado");
	}

	@Test
	void conImagenYOriginalDeElServicioResponde400() {
		when(servicio.atender(any(), any(), any(), anyLong())).thenReturn(Mono.error(new ErrorApi(
				HttpStatus.BAD_REQUEST, "cuerpo_invalido", "Se envía la imagen o «originalDe», no las dos")));

		enviar(formulario(WEBP, "filtro", "media", "originalDe", PROCESAMIENTO))
				.expectStatus().isBadRequest()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("cuerpo_invalido");
	}

	@Test
	void unOriginalDeAjenoOInexistenteResponde404() {
		when(servicio.atender(any(), any(), any(), anyLong())).thenReturn(Mono.error(new ErrorApi(
				HttpStatus.NOT_FOUND, "no_encontrado", "El procesamiento del que se toma el original no existe")));

		enviar(formulario(null, "filtro", "media", "originalDe", PROCESAMIENTO))
				.expectStatus().isNotFound()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_encontrado")
				.jsonPath("$.procesamientoId").doesNotExist();
	}

	@Test
	void unaSolicitudIdenticaEnCursoResponde409ConElIdDelQueSigueEnCurso() {
		when(servicio.atender(any(), any(), any(), anyLong())).thenReturn(Mono.error(new ErrorProcesamiento(
				new ErrorApi(HttpStatus.CONFLICT, "procesamiento_en_curso", "La misma solicitud sigue en curso"),
				PROCESAMIENTO)));

		enviar(formulario(null, "filtro", "media", "originalDe", PROCESAMIENTO))
				.expectStatus().isEqualTo(409)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("procesamiento_en_curso")
				.jsonPath("$.procesamientoId").isEqualTo(PROCESAMIENTO);
	}

	@Test
	void conImagenComoCampoDeTextoResponde400() {
		enviar(formulario(null, "filtro", "media", "imagen", "no es un archivo"))
				.expectStatus().isBadRequest()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("cuerpo_invalido");
		verifyNoInteractions(servicio);
	}

	@Test
	void unaPeticionQueNoEsMultipartResponde415() {
		conSesion().post().uri("/procesamientos")
				.contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"filtro\":\"media\"}")
				.exchange()
				.expectStatus().isEqualTo(415)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("formato_no_admitido");
		verifyNoInteractions(servicio);
	}

	@Test
	void masDe25MbResponde413SinLlamarAlServicio() {
		byte[] grande = new byte[ProcesamientosService.IMAGEN_MAXIMO_BYTES + 1];

		enviar(formulario(grande, "filtro", "media"))
				.expectStatus().isEqualTo(413)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("archivo_muy_grande");
		verifyNoInteractions(servicio);
	}

	@Test
	void unaImagenDeExactamente25MbLlegaAlServicio() {
		when(servicio.atender(any(), any(), any(), anyLong())).thenReturn(Mono.just(nuevo()));
		byte[] limite = new byte[ProcesamientosService.IMAGEN_MAXIMO_BYTES];

		enviar(formulario(limite, "filtro", "media")).expectStatus().isCreated();
	}

	@Test
	void unErrorDeValidacionDelServicioResponde422ConElCampo() {
		when(servicio.atender(any(), any(), any(), anyLong())).thenReturn(Mono.error(new ErrorApi(
				HttpStatus.UNPROCESSABLE_CONTENT, "parametro_invalido", "«intensidad» debe estar entre 3 y 10",
				"intensidad")));

		enviar(formulario(WEBP, "filtro", "laplaciano", "intensidad", "11"))
				.expectStatus().isEqualTo(422)
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("parametro_invalido")
				.jsonPath("$.campo").isEqualTo("intensidad")
				.jsonPath("$.procesamientoId").doesNotExist();
	}

	@Test
	void unErrorDespuesDeRegistrarLaSolicitudIncluyeElProcesamientoId() {
		when(servicio.atender(any(), any(), any(), anyLong())).thenReturn(Mono.error(new ErrorProcesamiento(
				new ErrorApi(HttpStatus.UNPROCESSABLE_CONTENT, "imagen_muy_pequena", "La imagen es demasiado pequeña"),
				PROCESAMIENTO)));

		enviar(formulario(WEBP, "filtro", "media"))
				.expectStatus().isEqualTo(422)
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("imagen_muy_pequena")
				.jsonPath("$.procesamientoId").isEqualTo(PROCESAMIENTO)
				.jsonPath("$.status").isEqualTo(422)
				.jsonPath("$.campo").doesNotExist();
	}

	@Test
	void conLaGpuCaidaResponde503ConElProcesamientoId() {
		when(servicio.atender(any(), any(), any(), anyLong())).thenReturn(Mono.error(new ErrorProcesamiento(
				new ErrorApi(HttpStatus.SERVICE_UNAVAILABLE, "gpu_no_disponible", "El servicio de filtros no está disponible"),
				PROCESAMIENTO)));

		enviar(formulario(WEBP, "filtro", "media"))
				.expectStatus().isEqualTo(503)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("gpu_no_disponible")
				.jsonPath("$.procesamientoId").isEqualTo(PROCESAMIENTO);
	}

	@Test
	void soloAceptaPost() {
		conSesion().get().uri("/procesamientos")
				.exchange()
				.expectStatus().isEqualTo(405)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("metodo_no_permitido");
	}
}
