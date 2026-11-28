package ups.psn.jcr.comun;

import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.reactive.server.SecurityMockServerConfigurers.mockJwt;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webflux.test.autoconfigure.WebFluxTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.security.oauth2.jwt.BadJwtException;
import org.springframework.security.oauth2.jwt.ReactiveJwtDecoder;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.reactive.server.WebTestClient;
import reactor.core.publisher.Mono;
import ups.psn.jcr.config.SeguridadConfig;
import ups.psn.jcr.salud.SaludController;
import ups.psn.jcr.salud.SaludService;
import ups.psn.jcr.salud.dto.SaludRespuesta;

@WebFluxTest({ RutaPruebaController.class, SaludController.class })
@Import({ SeguridadConfig.class, EscritorProblemas.class, ManejadorErrores.class })
class SeguridadRutasTest {

	@Autowired
	WebTestClient cliente;

	@MockitoBean
	ReactiveJwtDecoder decodificador;

	@MockitoBean
	SaludService saludService;

	@BeforeEach
	void configurar() {
		when(decodificador.decode(anyString())).thenReturn(Mono.error(new BadJwtException("firma inválida")));
		when(saludService.estado()).thenReturn(Mono.just(SaludRespuesta.de(true, true)));
	}

	@Test
	void rutaProtegidaSinTokenResponde401() {
		cliente.get().uri("/protegida")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody(String.class)
				.value(cuerpo -> org.assertj.core.api.Assertions.assertThat(cuerpo)
						.contains("\"codigo\":\"no_autenticado\"")
						.contains("\"status\":401")
						.doesNotContain("Exception")
						.doesNotContain("trace"));
	}

	@Test
	void rutaProtegidaConTokenMalFirmadoResponde401() {
		cliente.get().uri("/protegida")
				.header(HttpHeaders.AUTHORIZATION, "Bearer token.mal.firmado")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_autenticado")
				.jsonPath("$.instance").isEqualTo("/protegida");
	}

	@Test
	void rutaProtegidaConTokenValidoResponde200ConElSub() {
		cliente.mutateWith(mockJwt().jwt(jwt -> jwt.subject("usuario-1")))
				.get().uri("/protegida")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.usuario").isEqualTo("usuario-1");
	}

	@Test
	void saludEsPublica() {
		cliente.get().uri("/salud")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.estado").isEqualTo("ok")
				.jsonPath("$.baseDeDatos").isEqualTo("ok");
	}

	@Test
	void saludSoloAceptaGet() {
		cliente.post().uri("/salud")
				.exchange()
				.expectStatus().isUnauthorized();
	}

	@Test
	void otraRutaNoDeclaradaPublicaExigeToken() {
		cliente.get().uri("/usuarios/cualquiera")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_autenticado");
	}
}
