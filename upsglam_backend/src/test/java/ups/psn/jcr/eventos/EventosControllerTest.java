package ups.psn.jcr.eventos;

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
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webflux.test.autoconfigure.WebFluxTest;
import org.springframework.context.annotation.Import;
import org.springframework.core.ParameterizedTypeReference;
import org.springframework.http.MediaType;
import org.springframework.http.codec.ServerSentEvent;
import org.springframework.security.oauth2.jwt.ReactiveJwtDecoder;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.reactive.server.WebTestClient;
import reactor.core.publisher.Flux;
import ups.psn.jcr.comun.EscritorProblemas;
import ups.psn.jcr.comun.ManejadorErrores;
import ups.psn.jcr.config.JacksonConfig;
import ups.psn.jcr.config.SeguridadConfig;
import ups.psn.jcr.eventos.dto.ComentarioEliminadoEvento;
import ups.psn.jcr.eventos.dto.ComentarioNuevoEvento;
import ups.psn.jcr.eventos.dto.MeGustaEvento;
import ups.psn.jcr.publicaciones.dto.AutorRespuesta;
import ups.psn.jcr.social.dto.ComentarioRespuesta;

@WebFluxTest(EventosController.class)
@Import({ SeguridadConfig.class, EscritorProblemas.class, ManejadorErrores.class, JacksonConfig.class })
class EventosControllerTest {

	private static final String YO = "11111111-1111-4111-8111-111111111111";
	private static final String PUBLICACION = "44444444-4444-4444-8444-444444444444";
	private static final String COMENTARIO = "55555555-5555-4555-8555-555555555555";

	@Autowired
	WebTestClient cliente;

	@MockitoBean
	ReactiveJwtDecoder decodificador;

	@MockitoBean
	EventosService servicio;

	private WebTestClient conSesion() {
		return cliente.mutateWith(mockJwt().jwt(jwt -> jwt.subject(YO)));
	}

	private static ServerSentEvent<Object> sse(String evento, Object datos) {
		return ServerSentEvent.builder().event(evento).data(datos).build();
	}

	@Test
	void conTokenResponde200ConElFlujoYLosCamposDeLaApi() {
		ComentarioRespuesta comentario = new ComentarioRespuesta(COMENTARIO, new AutorRespuesta(YO, "paul_s", null),
				"[prueba] Muy buena foto", Instant.parse("2026-11-25T15:04:05Z"));
		when(servicio.suscribir(any())).thenReturn(Flux.just(
				ServerSentEvent.builder().comment("conectado").build(),
				sse("me_gusta", new MeGustaEvento(PUBLICACION, 12)),
				sse("comentario_nuevo", new ComentarioNuevoEvento(PUBLICACION, 5, comentario)),
				sse("comentario_eliminado", new ComentarioEliminadoEvento(PUBLICACION, 4, COMENTARIO))));

		List<ServerSentEvent<String>> recibidos = conSesion().get().uri("/eventos").accept(MediaType.TEXT_EVENT_STREAM)
				.exchange()
				.expectStatus().isOk()
				.expectHeader().contentTypeCompatibleWith(MediaType.TEXT_EVENT_STREAM)
				.returnResult(new ParameterizedTypeReference<ServerSentEvent<String>>() {
				}).getResponseBody()
				.collectList().block();

		assertThat(recibidos).hasSize(4);
		assertThat(recibidos.get(0).comment()).isEqualTo("conectado");
		assertThat(recibidos.get(1).event()).isEqualTo("me_gusta");
		assertThat(recibidos.get(1).data())
				.isEqualTo("{\"publicacionId\":\"" + PUBLICACION + "\",\"meGusta\":12}")
				.doesNotContain("meGustaMio");
		assertThat(recibidos.get(2).event()).isEqualTo("comentario_nuevo");
		assertThat(recibidos.get(2).data())
				.isEqualTo("{\"publicacionId\":\"" + PUBLICACION + "\",\"comentarios\":5,\"comentario\":{\"id\":\""
						+ COMENTARIO + "\",\"autor\":{\"id\":\"" + YO + "\",\"usuario\":\"paul_s\",\"avatarUrl\":null},"
						+ "\"texto\":\"[prueba] Muy buena foto\",\"creado\":\"2026-11-25T15:04:05Z\"}}");
		assertThat(recibidos.get(3).event()).isEqualTo("comentario_eliminado");
		assertThat(recibidos.get(3).data()).isEqualTo("{\"publicacionId\":\"" + PUBLICACION
				+ "\",\"comentarios\":4,\"comentarioId\":\"" + COMENTARIO + "\"}");
	}

	@Test
	void elUsuarioDelFlujoEsElClaimSubDelToken() {
		when(servicio.suscribir(any())).thenReturn(Flux.empty());

		conSesion().get().uri("/eventos").accept(MediaType.TEXT_EVENT_STREAM)
				.exchange()
				.expectStatus().isOk();

		verify(servicio).suscribir(UUID.fromString(YO));
	}

	@Test
	void sinTokenResponde401ConProblemDetailYNoAbreElFlujo() {
		cliente.get().uri("/eventos").accept(MediaType.TEXT_EVENT_STREAM)
				.exchange()
				.expectStatus().isUnauthorized()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_autenticado");
		verifyNoInteractions(servicio);
	}

	@Test
	void unMetodoDistintoDeGetNoEsAceptado() {
		conSesion().post().uri("/eventos")
				.exchange()
				.expectStatus().isEqualTo(405);
		verifyNoInteractions(servicio);
	}

	@Test
	void pedirOtroFormatoQueElFlujoDeEventosResponde406() {
		conSesion().get().uri("/eventos").accept(MediaType.APPLICATION_JSON)
				.exchange()
				.expectStatus().isEqualTo(406);
		verifyNoInteractions(servicio);
	}
}
