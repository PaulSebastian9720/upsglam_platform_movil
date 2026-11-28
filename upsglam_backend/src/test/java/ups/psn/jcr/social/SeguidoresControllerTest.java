package ups.psn.jcr.social;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.reactive.server.SecurityMockServerConfigurers.mockJwt;

import java.util.List;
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
import ups.psn.jcr.perfiles.dto.PerfilRespuesta;

@WebFluxTest(SeguidoresController.class)
@Import({ SeguridadConfig.class, EscritorProblemas.class, ManejadorErrores.class, JacksonConfig.class })
class SeguidoresControllerTest {

	private static final String YO = "11111111-1111-4111-8111-111111111111";
	private static final String OTRO = "22222222-2222-4222-8222-222222222222";

	@Autowired
	WebTestClient cliente;

	@MockitoBean
	ReactiveJwtDecoder decodificador;

	@MockitoBean
	SeguidoresService servicio;

	private WebTestClient conSesion() {
		return cliente.mutateWith(mockJwt().jwt(jwt -> jwt.subject(YO)));
	}

	private static PerfilRespuesta perfil(String id, long seguidores, boolean loSigo) {
		return new PerfilRespuesta(id, "usuario_dos", "Segundo Usuario", null, "[prueba] descripción", null, 2, 5,
				seguidores, loSigo);
	}

	private static <T> Mono<T> error(HttpStatus estado, String codigo, String campo) {
		return Mono.error(new ErrorApi(estado, codigo, "detalle", campo));
	}

	// PUT y DELETE /usuarios/{id}/seguir ---------------------------------------------------------

	@Test
	void seguirResponde200ConElPerfilSinCorreo() {
		when(servicio.seguir(any(), any())).thenReturn(Mono.just(perfil(OTRO, 4, true)));

		conSesion().put().uri("/usuarios/" + OTRO + "/seguir")
				.exchange()
				.expectStatus().isOk()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_JSON)
				.expectBody()
				.jsonPath("$.id").isEqualTo(OTRO)
				.jsonPath("$.usuario").isEqualTo("usuario_dos")
				.jsonPath("$.correo").doesNotExist()
				.jsonPath("$.seguidores").isEqualTo(4)
				.jsonPath("$.loSigo").isEqualTo(true)
				.jsonPath("$.avatarUrl").value(valor -> assertThat(valor).isNull());
		verify(servicio).seguir(UUID.fromString(YO), OTRO);
	}

	@Test
	void dejarDeSeguirResponde200ConLoSigoFalso() {
		when(servicio.dejarDeSeguir(any(), any())).thenReturn(Mono.just(perfil(OTRO, 3, false)));

		conSesion().delete().uri("/usuarios/" + OTRO + "/seguir")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.seguidores").isEqualTo(3)
				.jsonPath("$.loSigo").isEqualTo(false);
		verify(servicio).dejarDeSeguir(UUID.fromString(YO), OTRO);
	}

	@Test
	void seguirSinTokenResponde401() {
		cliente.put().uri("/usuarios/" + OTRO + "/seguir")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_autenticado");
		cliente.delete().uri("/usuarios/" + OTRO + "/seguir")
				.exchange()
				.expectStatus().isUnauthorized();
		verifyNoInteractions(servicio);
	}

	@Test
	void seguirseASiMismoResponde422ConElCampoId() {
		when(servicio.seguir(any(), any())).thenReturn(error(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "id"));
		when(servicio.dejarDeSeguir(any(), any()))
				.thenReturn(error(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "id"));

		conSesion().put().uri("/usuarios/" + YO + "/seguir")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("campo_invalido")
				.jsonPath("$.campo").isEqualTo("id");
		conSesion().delete().uri("/usuarios/" + YO + "/seguir")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectBody().jsonPath("$.campo").isEqualTo("id");
	}

	@Test
	void seguirUnUsuarioInexistenteResponde404() {
		when(servicio.seguir(any(), any())).thenReturn(error(HttpStatus.NOT_FOUND, "no_encontrado", null));
		when(servicio.dejarDeSeguir(any(), any())).thenReturn(error(HttpStatus.NOT_FOUND, "no_encontrado", null));

		conSesion().put().uri("/usuarios/" + OTRO + "/seguir")
				.exchange()
				.expectStatus().isNotFound()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_encontrado");
		conSesion().delete().uri("/usuarios/" + OTRO + "/seguir")
				.exchange()
				.expectStatus().isNotFound();
	}

	@Test
	void seguirConOtroMetodoResponde405() {
		conSesion().post().uri("/usuarios/" + OTRO + "/seguir")
				.exchange()
				.expectStatus().isEqualTo(405)
				.expectBody().jsonPath("$.codigo").isEqualTo("metodo_no_permitido");
	}

	// GET /usuarios/{id}/seguidores --------------------------------------------------------------

	@Test
	void seguidoresResponde200ConLaFormaPaginada() {
		when(servicio.seguidores(any(), any(), any(), any()))
				.thenReturn(Mono.just(new Pagina<>(List.of(perfil(OTRO, 1, true)), "Y3Vyc29y", true)));

		conSesion().get().uri("/usuarios/" + YO + "/seguidores?limite=1&cursor=abc")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.elementos.length()").isEqualTo(1)
				.jsonPath("$.elementos[0].id").isEqualTo(OTRO)
				.jsonPath("$.elementos[0].correo").doesNotExist()
				.jsonPath("$.elementos[0].loSigo").isEqualTo(true)
				.jsonPath("$.siguienteCursor").isEqualTo("Y3Vyc29y")
				.jsonPath("$.hayMas").isEqualTo(true);
		verify(servicio).seguidores(UUID.fromString(YO), YO, "1", "abc");
	}

	@Test
	void seguidoresSinParametrosPasaNulos() {
		when(servicio.seguidores(any(), any(), any(), any()))
				.thenReturn(Mono.just(new Pagina<>(List.of(), null, false)));

		conSesion().get().uri("/usuarios/" + YO + "/seguidores")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.elementos.length()").isEqualTo(0)
				.jsonPath("$.hayMas").isEqualTo(false);
		verify(servicio).seguidores(UUID.fromString(YO), YO, null, null);
	}

	@Test
	void seguidoresSinTokenResponde401() {
		cliente.get().uri("/usuarios/" + YO + "/seguidores")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_autenticado");
		verifyNoInteractions(servicio);
	}

	@Test
	void seguidoresDeOtraCuentaResponde403() {
		when(servicio.seguidores(any(), any(), any(), any())).thenReturn(error(HttpStatus.FORBIDDEN, "prohibido", null));

		conSesion().get().uri("/usuarios/" + OTRO + "/seguidores")
				.exchange()
				.expectStatus().isForbidden()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody().jsonPath("$.codigo").isEqualTo("prohibido");
	}

	@Test
	void seguidoresConLimiteOCursorInvalidosResponde422() {
		when(servicio.seguidores(any(), any(), any(), any()))
				.thenReturn(error(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "limite"));

		conSesion().get().uri("/usuarios/" + YO + "/seguidores?limite=0")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("campo_invalido")
				.jsonPath("$.campo").isEqualTo("limite");
	}

	// GET /yo/seguidos ---------------------------------------------------------------------------

	@Test
	void seguidosResponde200ConLaFormaPaginada() {
		when(servicio.seguidos(any(), any(), any()))
				.thenReturn(Mono.just(new Pagina<>(List.of(perfil(OTRO, 2, true)), null, false)));

		conSesion().get().uri("/yo/seguidos?limite=10")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.elementos.length()").isEqualTo(1)
				.jsonPath("$.elementos[0].id").isEqualTo(OTRO)
				.jsonPath("$.elementos[0].correo").doesNotExist()
				.jsonPath("$.elementos[0].loSigo").isEqualTo(true)
				.jsonPath("$.siguienteCursor").value(valor -> assertThat(valor).isNull())
				.jsonPath("$.hayMas").isEqualTo(false);
		verify(servicio).seguidos(UUID.fromString(YO), "10", null);
	}

	@Test
	void seguidosSinTokenResponde401() {
		cliente.get().uri("/yo/seguidos")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_autenticado");
		verifyNoInteractions(servicio);
	}

	@Test
	void seguidosConCursorInvalidoResponde422() {
		when(servicio.seguidos(any(), any(), any()))
				.thenReturn(error(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "cursor"));

		conSesion().get().uri("/yo/seguidos?cursor=basura")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectBody().jsonPath("$.campo").isEqualTo("cursor");
	}
}
