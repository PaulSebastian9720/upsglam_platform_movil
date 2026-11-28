package ups.psn.jcr.social;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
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
import ups.psn.jcr.publicaciones.dto.AutorRespuesta;
import ups.psn.jcr.social.dto.ComentarioRespuesta;
import ups.psn.jcr.social.dto.CrearComentarioPeticion;
import ups.psn.jcr.social.dto.MeGustaRespuesta;

@WebFluxTest(SocialController.class)
@Import({ SeguridadConfig.class, EscritorProblemas.class, ManejadorErrores.class, JacksonConfig.class })
class SocialControllerTest {

	private static final String YO = "11111111-1111-4111-8111-111111111111";
	private static final String PUBLICACION = "44444444-4444-4444-8444-444444444444";
	private static final String COMENTARIO = "55555555-5555-4555-8555-555555555555";

	@Autowired
	WebTestClient cliente;

	@MockitoBean
	ReactiveJwtDecoder decodificador;

	@MockitoBean
	SocialService servicio;

	private WebTestClient conSesion() {
		return cliente.mutateWith(mockJwt().jwt(jwt -> jwt.subject(YO)));
	}

	private static ComentarioRespuesta comentario() {
		return new ComentarioRespuesta(COMENTARIO, new AutorRespuesta(YO, "paul_s", null), "[prueba] Muy buena foto",
				Instant.parse("2026-11-25T15:04:05Z"));
	}

	private static <T> Mono<T> error(HttpStatus estado, String codigo, String campo) {
		return Mono.error(new ErrorApi(estado, codigo, "detalle", campo));
	}

	// PUT y DELETE /publicaciones/{id}/me-gusta -------------------------------------------------

	@Test
	void darMeGustaResponde200ConElTotalYMeGustaMio() {
		when(servicio.darMeGusta(any(), any())).thenReturn(Mono.just(new MeGustaRespuesta(PUBLICACION, 12, true)));

		conSesion().put().uri("/publicaciones/" + PUBLICACION + "/me-gusta")
				.exchange()
				.expectStatus().isOk()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_JSON)
				.expectBody()
				.jsonPath("$.publicacionId").isEqualTo(PUBLICACION)
				.jsonPath("$.meGusta").isEqualTo(12)
				.jsonPath("$.meGustaMio").isEqualTo(true);
		verify(servicio).darMeGusta(UUID.fromString(YO), PUBLICACION);
	}

	@Test
	void quitarMeGustaResponde200ConMeGustaMioFalso() {
		when(servicio.quitarMeGusta(any(), any())).thenReturn(Mono.just(new MeGustaRespuesta(PUBLICACION, 11, false)));

		conSesion().delete().uri("/publicaciones/" + PUBLICACION + "/me-gusta")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.meGusta").isEqualTo(11)
				.jsonPath("$.meGustaMio").isEqualTo(false);
		verify(servicio).quitarMeGusta(UUID.fromString(YO), PUBLICACION);
	}

	@Test
	void meGustaSinTokenResponde401() {
		cliente.put().uri("/publicaciones/" + PUBLICACION + "/me-gusta")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_autenticado");
		cliente.delete().uri("/publicaciones/" + PUBLICACION + "/me-gusta")
				.exchange()
				.expectStatus().isUnauthorized();
		verifyNoInteractions(servicio);
	}

	@Test
	void meGustaSobreUnaPublicacionNoVisibleResponde404() {
		when(servicio.darMeGusta(any(), any())).thenReturn(error(HttpStatus.NOT_FOUND, "no_encontrado", null));
		when(servicio.quitarMeGusta(any(), any())).thenReturn(error(HttpStatus.NOT_FOUND, "no_encontrado", null));

		conSesion().put().uri("/publicaciones/" + PUBLICACION + "/me-gusta")
				.exchange()
				.expectStatus().isNotFound()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody().jsonPath("$.codigo").isEqualTo("no_encontrado");
		conSesion().delete().uri("/publicaciones/" + PUBLICACION + "/me-gusta")
				.exchange()
				.expectStatus().isNotFound();
	}

	@Test
	void meGustaConOtroMetodoResponde405() {
		conSesion().post().uri("/publicaciones/" + PUBLICACION + "/me-gusta")
				.exchange()
				.expectStatus().isEqualTo(405)
				.expectBody().jsonPath("$.codigo").isEqualTo("metodo_no_permitido");
	}

	// GET /publicaciones/{id}/comentarios -------------------------------------------------------

	@Test
	void comentariosResponde200ConLaFormaPaginada() {
		when(servicio.comentarios(any(), any(), any(), any())).thenReturn(Mono.just(new Pagina<>(
				List.of(comentario()), "Y3Vyc29y", true)));

		conSesion().get().uri("/publicaciones/" + PUBLICACION + "/comentarios?limite=1&cursor=abc")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.elementos.length()").isEqualTo(1)
				.jsonPath("$.elementos[0].id").isEqualTo(COMENTARIO)
				.jsonPath("$.elementos[0].autor.id").isEqualTo(YO)
				.jsonPath("$.elementos[0].autor.usuario").isEqualTo("paul_s")
				.jsonPath("$.elementos[0].autor.avatarUrl").value(valor -> assertThat(valor).isNull())
				.jsonPath("$.elementos[0].texto").isEqualTo("[prueba] Muy buena foto")
				.jsonPath("$.elementos[0].creado").isEqualTo("2026-11-25T15:04:05Z")
				.jsonPath("$.siguienteCursor").isEqualTo("Y3Vyc29y")
				.jsonPath("$.hayMas").isEqualTo(true);
		verify(servicio).comentarios(UUID.fromString(YO), PUBLICACION, "1", "abc");
	}

	@Test
	void comentariosSinParametrosPasaNulos() {
		when(servicio.comentarios(any(), any(), any(), any())).thenReturn(Mono.just(new Pagina<>(List.of(), null, false)));

		conSesion().get().uri("/publicaciones/" + PUBLICACION + "/comentarios")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.elementos.length()").isEqualTo(0)
				.jsonPath("$.siguienteCursor").value(valor -> assertThat(valor).isNull())
				.jsonPath("$.hayMas").isEqualTo(false);
		verify(servicio).comentarios(UUID.fromString(YO), PUBLICACION, null, null);
	}

	@Test
	void comentariosSinTokenResponde401() {
		cliente.get().uri("/publicaciones/" + PUBLICACION + "/comentarios")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_autenticado");
		verifyNoInteractions(servicio);
	}

	@Test
	void comentariosConLimiteOCursorInvalidosResponde422() {
		when(servicio.comentarios(any(), any(), any(), any()))
				.thenReturn(error(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "limite"));

		conSesion().get().uri("/publicaciones/" + PUBLICACION + "/comentarios?limite=0")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("campo_invalido")
				.jsonPath("$.campo").isEqualTo("limite");
	}

	@Test
	void comentariosDeUnaPublicacionNoVisibleResponde404() {
		when(servicio.comentarios(any(), any(), any(), any())).thenReturn(error(HttpStatus.NOT_FOUND, "no_encontrado", null));

		conSesion().get().uri("/publicaciones/" + PUBLICACION + "/comentarios")
				.exchange()
				.expectStatus().isNotFound()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_encontrado");
	}

	// POST /publicaciones/{id}/comentarios ------------------------------------------------------

	@Test
	void comentarResponde201ConElComentario() {
		when(servicio.comentar(any(), any(), any())).thenReturn(Mono.just(comentario()));

		conSesion().post().uri("/publicaciones/" + PUBLICACION + "/comentarios").contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"texto\":\"[prueba] Muy buena foto\"}")
				.exchange()
				.expectStatus().isCreated()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_JSON)
				.expectBody()
				.jsonPath("$.id").isEqualTo(COMENTARIO)
				.jsonPath("$.autor.usuario").isEqualTo("paul_s")
				.jsonPath("$.texto").isEqualTo("[prueba] Muy buena foto")
				.jsonPath("$.creado").isEqualTo("2026-11-25T15:04:05Z");
		ArgumentCaptor<CrearComentarioPeticion> captura = ArgumentCaptor.forClass(CrearComentarioPeticion.class);
		verify(servicio).comentar(any(), any(), captura.capture());
		assertThat(captura.getValue()).isEqualTo(new CrearComentarioPeticion("[prueba] Muy buena foto"));
	}

	@Test
	void comentarSinTokenResponde401() {
		cliente.post().uri("/publicaciones/" + PUBLICACION + "/comentarios").contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"texto\":\"[prueba] hola\"}")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_autenticado");
		verifyNoInteractions(servicio);
	}

	@Test
	void comentarConCuerpoMalFormadoOSinCuerpoResponde400() {
		conSesion().post().uri("/publicaciones/" + PUBLICACION + "/comentarios").contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"texto\":")
				.exchange()
				.expectStatus().isBadRequest()
				.expectBody().jsonPath("$.codigo").isEqualTo("cuerpo_invalido");
		conSesion().post().uri("/publicaciones/" + PUBLICACION + "/comentarios").contentType(MediaType.APPLICATION_JSON)
				.exchange()
				.expectStatus().isBadRequest()
				.expectBody().jsonPath("$.codigo").isEqualTo("cuerpo_invalido");
		verifyNoInteractions(servicio);
	}

	@Test
	void comentarConUnTipoEquivocadoResponde400() {
		conSesion().post().uri("/publicaciones/" + PUBLICACION + "/comentarios").contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"texto\":123}")
				.exchange()
				.expectStatus().isBadRequest()
				.expectBody().jsonPath("$.codigo").isEqualTo("cuerpo_invalido");
		verifyNoInteractions(servicio);
	}

	@Test
	void comentarConUnTextoInvalidoResponde422ConElCampo() {
		when(servicio.comentar(any(), any(), any())).thenReturn(error(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "texto"));

		conSesion().post().uri("/publicaciones/" + PUBLICACION + "/comentarios").contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"texto\":\"   \"}")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("campo_invalido")
				.jsonPath("$.campo").isEqualTo("texto");
	}

	@Test
	void comentarEnUnaPublicacionNoVisibleResponde404() {
		when(servicio.comentar(any(), any(), any())).thenReturn(error(HttpStatus.NOT_FOUND, "no_encontrado", null));

		conSesion().post().uri("/publicaciones/" + PUBLICACION + "/comentarios").contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"texto\":\"[prueba] hola\"}")
				.exchange()
				.expectStatus().isNotFound()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_encontrado");
	}

	// DELETE /comentarios/{id} ------------------------------------------------------------------

	@Test
	void eliminarUnComentarioResponde204SinCuerpo() {
		when(servicio.eliminarComentario(any(), any())).thenReturn(Mono.empty());

		conSesion().delete().uri("/comentarios/" + COMENTARIO)
				.exchange()
				.expectStatus().isNoContent()
				.expectBody().isEmpty();
		verify(servicio).eliminarComentario(UUID.fromString(YO), COMENTARIO);
	}

	@Test
	void eliminarSinTokenResponde401() {
		cliente.delete().uri("/comentarios/" + COMENTARIO)
				.exchange()
				.expectStatus().isUnauthorized()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_autenticado");
		verifyNoInteractions(servicio);
	}

	@Test
	void eliminarUnComentarioAjenoResponde403() {
		when(servicio.eliminarComentario(any(), any())).thenReturn(error(HttpStatus.FORBIDDEN, "prohibido", null));

		conSesion().delete().uri("/comentarios/" + COMENTARIO)
				.exchange()
				.expectStatus().isForbidden()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody().jsonPath("$.codigo").isEqualTo("prohibido");
	}

	@Test
	void eliminarUnComentarioInexistenteResponde404() {
		when(servicio.eliminarComentario(any(), any())).thenReturn(error(HttpStatus.NOT_FOUND, "no_encontrado", null));

		conSesion().delete().uri("/comentarios/" + COMENTARIO)
				.exchange()
				.expectStatus().isNotFound()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_encontrado");
	}

	@Test
	void eliminarConOtroMetodoResponde405() {
		conSesion().put().uri("/comentarios/" + COMENTARIO)
				.exchange()
				.expectStatus().isEqualTo(405)
				.expectBody().jsonPath("$.codigo").isEqualTo("metodo_no_permitido");
	}
}
