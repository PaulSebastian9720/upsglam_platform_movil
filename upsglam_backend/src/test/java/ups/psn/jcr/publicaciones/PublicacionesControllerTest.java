package ups.psn.jcr.publicaciones;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.reactive.server.SecurityMockServerConfigurers.mockJwt;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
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
import ups.psn.jcr.publicaciones.dto.ActualizarPublicacionPeticion;
import ups.psn.jcr.publicaciones.dto.AutorRespuesta;
import ups.psn.jcr.publicaciones.dto.CrearPublicacionPeticion;
import ups.psn.jcr.publicaciones.dto.PublicacionRespuesta;

@WebFluxTest(PublicacionesController.class)
@Import({ SeguridadConfig.class, EscritorProblemas.class, ManejadorErrores.class, JacksonConfig.class })
class PublicacionesControllerTest {

	private static final String YO = "11111111-1111-4111-8111-111111111111";
	private static final String PUBLICACION = "44444444-4444-4444-8444-444444444444";
	private static final String PROCESAMIENTO = "33333333-3333-4333-8333-333333333333";

	@Autowired
	WebTestClient cliente;

	@MockitoBean
	ReactiveJwtDecoder decodificador;

	@MockitoBean
	PublicacionesService servicio;

	private WebTestClient conSesion() {
		return cliente.mutateWith(mockJwt().jwt(jwt -> jwt.subject(YO)));
	}

	private static PublicacionRespuesta publicacion() {
		return new PublicacionRespuesta(PUBLICACION, new AutorRespuesta(YO, "paul_s", null),
				"https://firma/imagen", "resultados/" + YO + "/" + PROCESAMIENTO + ".jpg", "ups", "[prueba] texto",
				12, true, 5, false, Instant.parse("2026-11-25T15:04:05Z"));
	}

	private static <T> Mono<T> error(HttpStatus estado, String codigo, String campo) {
		return Mono.error(new ErrorApi(estado, codigo, "detalle", campo));
	}

	// POST /publicaciones -----------------------------------------------------------------------

	@Test
	void publicarResponde201ConElEsquemaDeLaPublicacion() {
		when(servicio.publicar(any(), any())).thenReturn(Mono.just(publicacion()));

		conSesion().post().uri("/publicaciones").contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"procesamientoId\":\"" + PROCESAMIENTO + "\",\"texto\":\"[prueba] texto\",\"privada\":false}")
				.exchange()
				.expectStatus().isCreated()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_JSON)
				.expectBody()
				.jsonPath("$.id").isEqualTo(PUBLICACION)
				.jsonPath("$.autor.id").isEqualTo(YO)
				.jsonPath("$.autor.usuario").isEqualTo("paul_s")
				.jsonPath("$.autor.avatarUrl").value(valor -> assertThat(valor).isNull())
				.jsonPath("$.imagenUrl").isEqualTo("https://firma/imagen")
				.jsonPath("$.imagenClave").isEqualTo("resultados/" + YO + "/" + PROCESAMIENTO + ".jpg")
				.jsonPath("$.filtro").isEqualTo("ups")
				.jsonPath("$.texto").isEqualTo("[prueba] texto")
				.jsonPath("$.meGusta").isEqualTo(12)
				.jsonPath("$.meGustaMio").isEqualTo(true)
				.jsonPath("$.comentarios").isEqualTo(5)
				.jsonPath("$.privada").isEqualTo(false)
				.jsonPath("$.creada").isEqualTo("2026-11-25T15:04:05Z");

		ArgumentCaptor<CrearPublicacionPeticion> captura = ArgumentCaptor.forClass(CrearPublicacionPeticion.class);
		verify(servicio).publicar(eq(UUID.fromString(YO)), captura.capture());
		assertThat(captura.getValue()).isEqualTo(new CrearPublicacionPeticion(PROCESAMIENTO, "[prueba] texto", false));
	}

	@Test
	void publicarSinTokenResponde401() {
		cliente.post().uri("/publicaciones").contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"procesamientoId\":\"" + PROCESAMIENTO + "\"}")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_autenticado");
		verifyNoInteractions(servicio);
	}

	@Test
	void publicarConCuerpoMalFormadoResponde400() {
		conSesion().post().uri("/publicaciones").contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"procesamientoId\":")
				.exchange()
				.expectStatus().isBadRequest()
				.expectBody().jsonPath("$.codigo").isEqualTo("cuerpo_invalido");
		verifyNoInteractions(servicio);
	}

	@Test
	void publicarConUnTipoEquivocadoResponde400() {
		conSesion().post().uri("/publicaciones").contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"procesamientoId\":\"" + PROCESAMIENTO + "\",\"texto\":123}")
				.exchange()
				.expectStatus().isBadRequest()
				.expectBody().jsonPath("$.codigo").isEqualTo("cuerpo_invalido");
		verifyNoInteractions(servicio);
	}

	@Test
	void publicarSinCuerpoResponde400() {
		conSesion().post().uri("/publicaciones").contentType(MediaType.APPLICATION_JSON)
				.exchange()
				.expectStatus().isBadRequest()
				.expectBody().jsonPath("$.codigo").isEqualTo("cuerpo_invalido");
		verifyNoInteractions(servicio);
	}

	@Test
	void publicarConUnTextoDemasiadoLargoResponde422ConElCampo() {
		when(servicio.publicar(any(), any())).thenReturn(error(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "texto"));

		conSesion().post().uri("/publicaciones").contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"procesamientoId\":\"" + PROCESAMIENTO + "\",\"texto\":\"x\"}")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("campo_invalido")
				.jsonPath("$.campo").isEqualTo("texto");
	}

	@Test
	void publicarUnProcesamientoAjenoResponde404() {
		when(servicio.publicar(any(), any())).thenReturn(error(HttpStatus.NOT_FOUND, "no_encontrado", null));

		conSesion().post().uri("/publicaciones").contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"procesamientoId\":\"" + PROCESAMIENTO + "\"}")
				.exchange()
				.expectStatus().isNotFound()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_encontrado");
	}

	@Test
	void publicarUnProcesamientoNoListoOYaPublicadoResponde409ConSuCodigo() {
		when(servicio.publicar(any(), any()))
				.thenReturn(error(HttpStatus.CONFLICT, "procesamiento_no_listo", null))
				.thenReturn(error(HttpStatus.CONFLICT, "ya_publicado", null));

		conSesion().post().uri("/publicaciones").contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"procesamientoId\":\"" + PROCESAMIENTO + "\"}")
				.exchange()
				.expectStatus().isEqualTo(409)
				.expectBody().jsonPath("$.codigo").isEqualTo("procesamiento_no_listo");
		conSesion().post().uri("/publicaciones").contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"procesamientoId\":\"" + PROCESAMIENTO + "\"}")
				.exchange()
				.expectStatus().isEqualTo(409)
				.expectBody().jsonPath("$.codigo").isEqualTo("ya_publicado");
	}

	// GET /publicaciones ------------------------------------------------------------------------

	@Test
	void inicioResponde200ConLaFormaPaginada() {
		when(servicio.inicio(any(), any(), any())).thenReturn(Mono.just(new Pagina<>(
				List.of(publicacion()), "Y3Vyc29y", true)));

		conSesion().get().uri("/publicaciones?limite=1")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.elementos.length()").isEqualTo(1)
				.jsonPath("$.elementos[0].id").isEqualTo(PUBLICACION)
				.jsonPath("$.siguienteCursor").isEqualTo("Y3Vyc29y")
				.jsonPath("$.hayMas").isEqualTo(true);
		verify(servicio).inicio(UUID.fromString(YO), "1", null);
	}

	@Test
	void inicioPasaLimiteYCursorComoTextoYSinParametrosRecibeNulos() {
		when(servicio.inicio(any(), any(), any())).thenReturn(Mono.just(new Pagina<>(List.of(), null, false)));

		conSesion().get().uri("/publicaciones?limite=5&cursor=abc").exchange().expectStatus().isOk();
		conSesion().get().uri("/publicaciones").exchange().expectStatus().isOk()
				.expectBody().jsonPath("$.elementos.length()").isEqualTo(0).jsonPath("$.hayMas").isEqualTo(false);

		verify(servicio).inicio(UUID.fromString(YO), "5", "abc");
		verify(servicio).inicio(UUID.fromString(YO), null, null);
	}

	@Test
	void inicioConLimiteInvalidoResponde422ConElCampo() {
		when(servicio.inicio(any(), eq("0"), isNull())).thenReturn(error(HttpStatus.UNPROCESSABLE_CONTENT,
				"campo_invalido", "limite"));

		conSesion().get().uri("/publicaciones?limite=0")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("campo_invalido")
				.jsonPath("$.campo").isEqualTo("limite");
	}

	@Test
	void inicioSinTokenResponde401() {
		cliente.get().uri("/publicaciones").exchange().expectStatus().isUnauthorized()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_autenticado");
		verifyNoInteractions(servicio);
	}

	@Test
	void inicioConUnTokenInvalidoResponde401() {
		when(decodificador.decode(any())).thenReturn(Mono.error(new org.springframework.security.oauth2.jwt.BadJwtException("mal")));

		cliente.get().uri("/publicaciones").header("Authorization", "Bearer token.invalido.firma")
				.exchange().expectStatus().isUnauthorized()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_autenticado");
		verifyNoInteractions(servicio);
	}

	// GET /usuarios/{id}/publicaciones ---------------------------------------------------------

	@Test
	void lasPublicacionesDeUnUsuarioResponden200YPasanElIdDeLaRuta() {
		when(servicio.deUsuario(any(), any(), any(), any())).thenReturn(Mono.just(new Pagina<>(
				List.of(publicacion()), null, false)));

		conSesion().get().uri("/usuarios/" + PUBLICACION + "/publicaciones?limite=18&cursor=abc")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.elementos[0].autor.usuario").isEqualTo("paul_s")
				.jsonPath("$.siguienteCursor").value(valor -> assertThat(valor).isNull())
				.jsonPath("$.hayMas").isEqualTo(false);
		verify(servicio).deUsuario(UUID.fromString(YO), PUBLICACION, "18", "abc");
	}

	@Test
	void lasPublicacionesDeUnUsuarioInexistenteResponden404() {
		when(servicio.deUsuario(any(), any(), any(), any())).thenReturn(error(HttpStatus.NOT_FOUND, "no_encontrado", null));

		conSesion().get().uri("/usuarios/" + PUBLICACION + "/publicaciones")
				.exchange()
				.expectStatus().isNotFound()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_encontrado");
	}

	@Test
	void lasPublicacionesDeUnUsuarioConCursorInvalidoResponden422() {
		when(servicio.deUsuario(any(), any(), any(), any())).thenReturn(error(HttpStatus.UNPROCESSABLE_CONTENT,
				"campo_invalido", "cursor"));

		conSesion().get().uri("/usuarios/" + PUBLICACION + "/publicaciones?cursor=zzz")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectBody().jsonPath("$.campo").isEqualTo("cursor");
	}

	@Test
	void lasPublicacionesDeUnUsuarioSinTokenResponden401() {
		cliente.get().uri("/usuarios/" + PUBLICACION + "/publicaciones").exchange().expectStatus().isUnauthorized();
		verifyNoInteractions(servicio);
	}

	// GET /publicaciones/{id} -------------------------------------------------------------------

	@Test
	void elDetalleResponde200() {
		when(servicio.detalle(any(), any())).thenReturn(Mono.just(publicacion()));

		conSesion().get().uri("/publicaciones/" + PUBLICACION)
				.exchange()
				.expectStatus().isOk()
				.expectBody().jsonPath("$.id").isEqualTo(PUBLICACION);
		verify(servicio).detalle(UUID.fromString(YO), PUBLICACION);
	}

	@Test
	void elDetalleDeUnaPrivadaAjenaResponde404() {
		when(servicio.detalle(any(), any())).thenReturn(error(HttpStatus.NOT_FOUND, "no_encontrado", null));

		conSesion().get().uri("/publicaciones/" + PUBLICACION)
				.exchange()
				.expectStatus().isNotFound()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody().jsonPath("$.codigo").isEqualTo("no_encontrado");
	}

	@Test
	void elDetalleSinTokenResponde401() {
		cliente.get().uri("/publicaciones/" + PUBLICACION).exchange().expectStatus().isUnauthorized();
		verifyNoInteractions(servicio);
	}

	// PATCH /publicaciones/{id} -----------------------------------------------------------------

	@Test
	void actualizarResponde200ConLaPublicacionActualizada() {
		when(servicio.actualizar(any(), any(), any())).thenReturn(Mono.just(publicacion()));

		conSesion().patch().uri("/publicaciones/" + PUBLICACION).contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"texto\":\"Nuevo texto\",\"privada\":true}")
				.exchange()
				.expectStatus().isOk()
				.expectBody().jsonPath("$.id").isEqualTo(PUBLICACION);
		verify(servicio).actualizar(UUID.fromString(YO), PUBLICACION, new ActualizarPublicacionPeticion("Nuevo texto", true));
	}

	@Test
	void actualizarSinTokenResponde401() {
		cliente.patch().uri("/publicaciones/" + PUBLICACION).contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"texto\":\"x\"}")
				.exchange().expectStatus().isUnauthorized();
		verifyNoInteractions(servicio);
	}

	@Test
	void actualizarConCuerpoInvalidoResponde400() {
		conSesion().patch().uri("/publicaciones/" + PUBLICACION).contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"privada\":\"quizá\"}")
				.exchange()
				.expectStatus().isBadRequest()
				.expectBody().jsonPath("$.codigo").isEqualTo("cuerpo_invalido");
		verifyNoInteractions(servicio);
	}

	@Test
	void actualizarSinCamposResponde422() {
		when(servicio.actualizar(any(), any(), any())).thenReturn(error(HttpStatus.UNPROCESSABLE_CONTENT,
				"campo_invalido", null));

		conSesion().patch().uri("/publicaciones/" + PUBLICACION).contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{}")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectBody().jsonPath("$.codigo").isEqualTo("campo_invalido");
	}

	@Test
	void actualizarUnaPublicaAjenaResponde403() {
		when(servicio.actualizar(any(), any(), any())).thenReturn(error(HttpStatus.FORBIDDEN, "prohibido", null));

		conSesion().patch().uri("/publicaciones/" + PUBLICACION).contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"texto\":\"x\"}")
				.exchange()
				.expectStatus().isForbidden()
				.expectBody().jsonPath("$.codigo").isEqualTo("prohibido");
	}

	@Test
	void actualizarUnaPrivadaAjenaResponde404() {
		when(servicio.actualizar(any(), any(), any())).thenReturn(error(HttpStatus.NOT_FOUND, "no_encontrado", null));

		conSesion().patch().uri("/publicaciones/" + PUBLICACION).contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"texto\":\"x\"}")
				.exchange()
				.expectStatus().isNotFound();
	}

	// DELETE /publicaciones/{id} ----------------------------------------------------------------

	@Test
	void eliminarResponde204SinCuerpo() {
		when(servicio.eliminar(any(), any())).thenReturn(Mono.empty());

		conSesion().delete().uri("/publicaciones/" + PUBLICACION)
				.exchange()
				.expectStatus().isNoContent()
				.expectBody().isEmpty();
		verify(servicio).eliminar(UUID.fromString(YO), PUBLICACION);
	}

	@Test
	void eliminarSinTokenResponde401() {
		cliente.delete().uri("/publicaciones/" + PUBLICACION).exchange().expectStatus().isUnauthorized();
		verifyNoInteractions(servicio);
	}

	@Test
	void eliminarUnaPublicaAjenaResponde403() {
		when(servicio.eliminar(any(), any())).thenReturn(error(HttpStatus.FORBIDDEN, "prohibido", null));

		conSesion().delete().uri("/publicaciones/" + PUBLICACION)
				.exchange()
				.expectStatus().isForbidden()
				.expectBody().jsonPath("$.codigo").isEqualTo("prohibido");
	}

	@Test
	void eliminarUnaInexistenteOPrivadaAjenaResponde404() {
		when(servicio.eliminar(any(), any())).thenReturn(error(HttpStatus.NOT_FOUND, "no_encontrado", null));

		conSesion().delete().uri("/publicaciones/" + PUBLICACION)
				.exchange()
				.expectStatus().isNotFound()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_encontrado");
	}

	@Test
	void unMetodoNoPermitidoResponde405() {
		conSesion().put().uri("/publicaciones/" + PUBLICACION)
				.exchange()
				.expectStatus().isEqualTo(405)
				.expectBody().jsonPath("$.codigo").isEqualTo("metodo_no_permitido");
		verifyNoInteractions(servicio);
	}
}
