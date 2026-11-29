package ups.psn.jcr.comun;

import static org.springframework.security.test.web.reactive.server.SecurityMockServerConfigurers.mockJwt;

import java.time.Duration;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webflux.test.autoconfigure.WebFluxTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.MediaType;
import org.springframework.security.oauth2.jwt.ReactiveJwtDecoder;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.reactive.server.WebTestClient;
import ups.psn.jcr.config.SeguridadConfig;

@WebFluxTest(RutaPruebaController.class)
@Import({ SeguridadConfig.class, EscritorProblemas.class, ManejadorErrores.class })
class ManejadorErroresTest {

	@Autowired
	WebTestClient cliente;

	@MockitoBean
	ReactiveJwtDecoder decodificador;

	private WebTestClient conSesion() {
		// El tiempo de espera por defecto (5 s) se agota con la máquina cargada.
		return cliente.mutate().responseTimeout(Duration.ofSeconds(30)).build().mutateWith(mockJwt());
	}

	@Test
	void loscamposAdicionalesDelErrorSeIncluyenEnElCuerpo() {
		conSesion().get().uri("/con-adicionales")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("imagen_muy_pequena")
				.jsonPath("$.procesamientoId").isEqualTo("abc");
	}

	@Test
	void campoInvalidoResponde422ConElCampo() {
		conSesion().post().uri("/validacion")
				.contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"nombre\":\"demasiado largo\"}")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.status").isEqualTo(422)
				.jsonPath("$.codigo").isEqualTo("campo_invalido")
				.jsonPath("$.campo").isEqualTo("nombre")
				.jsonPath("$.detail").isEqualTo("Admite hasta 5 caracteres")
				.jsonPath("$.instance").isEqualTo("/validacion");
	}

	@Test
	void campoAusenteResponde422() {
		conSesion().post().uri("/validacion")
				.contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{}")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("campo_invalido")
				.jsonPath("$.campo").isEqualTo("nombre");
	}

	@Test
	void jsonMalFormadoResponde400() {
		conSesion().post().uri("/validacion")
				.contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{no es json")
				.exchange()
				.expectStatus().isBadRequest()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("cuerpo_invalido")
				.jsonPath("$.campo").doesNotExist();
	}

	@Test
	void cuerpoAusenteResponde400() {
		conSesion().post().uri("/validacion")
				.contentType(MediaType.APPLICATION_JSON)
				.exchange()
				.expectStatus().isBadRequest()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("cuerpo_invalido");
	}

	@Test
	void errorDeNegocioConservaEstadoYCodigo() {
		conSesion().get().uri("/negocio")
				.exchange()
				.expectStatus().isEqualTo(409)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("ya_publicado")
				.jsonPath("$.title").isEqualTo("Conflict");
	}

	@Test
	void falloInesperadoResponde500SinDetalleInterno() {
		conSesion().get().uri("/explota")
				.exchange()
				.expectStatus().isEqualTo(500)
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody(String.class)
				.value(cuerpo -> {
					org.assertj.core.api.Assertions.assertThat(cuerpo)
							.contains("\"codigo\":\"error_interno\"")
							.doesNotContain("secreta")
							.doesNotContain("postgresql")
							.doesNotContain("IllegalStateException")
							.doesNotContain("trace")
							.doesNotContain("at ups.psn");
				});
	}

	@Test
	void rutaInexistenteResponde404() {
		conSesion().get().uri("/no-existe")
				.exchange()
				.expectStatus().isNotFound()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_encontrado");
	}

	@Test
	void metodoNoPermitidoResponde405() {
		conSesion().post().uri("/protegida")
				.exchange()
				.expectStatus().isEqualTo(405)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("metodo_no_permitido");
	}
}
