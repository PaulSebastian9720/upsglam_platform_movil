package ups.psn.jcr.procesamientos;

import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.reactive.server.SecurityMockServerConfigurers.mockJwt;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webflux.test.autoconfigure.WebFluxTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.security.oauth2.jwt.BadJwtException;
import org.springframework.security.oauth2.jwt.ReactiveJwtDecoder;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.reactive.server.WebTestClient;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.EscritorProblemas;
import ups.psn.jcr.comun.ManejadorErrores;
import ups.psn.jcr.config.FiltrosConfig;
import ups.psn.jcr.config.JacksonConfig;
import ups.psn.jcr.config.SeguridadConfig;

/** Usa el catálogo real de {@code application.yaml}. */
@WebFluxTest(FiltrosController.class)
@Import({ SeguridadConfig.class, EscritorProblemas.class, ManejadorErrores.class, JacksonConfig.class,
		FiltrosConfig.class, CatalogoFiltros.class })
class FiltrosControllerTest {

	/** El catálogo de api.md §6.1. */
	private static final String CATALOGO = """
			[
			  { "filtro": "media", "parametros": [
			      { "nombre": "nivel", "tipo": "opcion", "valores": ["bajo", "medio", "fuerte"], "defecto": "medio" } ] },
			  { "filtro": "nitidez", "parametros": [
			      { "nombre": "intensidad", "tipo": "numero", "minimo": 0, "maximo": 2, "defecto": 1 } ] },
			  { "filtro": "laplaciano", "parametros": [
			      { "nombre": "intensidad", "tipo": "numero", "minimo": 3, "maximo": 10, "defecto": 6 } ] },
			  { "filtro": "relieve", "parametros": [
			      { "nombre": "intensidad", "tipo": "numero", "minimo": 0, "maximo": 2, "defecto": 1 } ] },
			  { "filtro": "ups", "parametros": [] },
			  { "filtro": "cromatica", "parametros": [
			      { "nombre": "variante", "tipo": "opcion", "valores": ["horizontal", "vertical", "extremo"], "defecto": "horizontal" } ] }
			]
			""";

	@Autowired
	WebTestClient cliente;

	@MockitoBean
	ReactiveJwtDecoder decodificador;

	@BeforeEach
	void configurar() {
		when(decodificador.decode(anyString())).thenReturn(Mono.error(new BadJwtException("firma inválida")));
	}

	private WebTestClient conSesion() {
		return cliente.mutateWith(mockJwt().jwt(jwt -> jwt.subject("11111111-1111-4111-8111-111111111111")));
	}

	@Test
	void devuelveExactamenteElCatalogoDeLaApi() {
		conSesion().get().uri("/filtros")
				.exchange()
				.expectStatus().isOk()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_JSON)
				.expectBody().json(CATALOGO, true);
	}

	@Test
	void cadaParametroSoloLlevaLosCamposDeSuTipo() {
		conSesion().get().uri("/filtros")
				.exchange()
				.expectBody()
				.jsonPath("$[0].parametros[0].minimo").doesNotExist()
				.jsonPath("$[0].parametros[0].maximo").doesNotExist()
				.jsonPath("$[1].parametros[0].valores").doesNotExist()
				.jsonPath("$[4].parametros").isEmpty();
	}

	@Test
	void losNumerosSePublicanSinDecimalesInnecesarios() {
		conSesion().get().uri("/filtros")
				.exchange()
				.expectBody(String.class)
				.value(cuerpo -> org.assertj.core.api.Assertions.assertThat(cuerpo)
						.contains("\"minimo\":0,\"maximo\":2,\"defecto\":1}")
						.contains("\"minimo\":3,\"maximo\":10,\"defecto\":6}"));
	}

	@Test
	void sinTokenResponde401() {
		cliente.get().uri("/filtros")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody().jsonPath("$.codigo").isEqualTo("no_autenticado");
	}

	@Test
	void conUnTokenInvalidoResponde401() {
		cliente.get().uri("/filtros")
				.header(HttpHeaders.AUTHORIZATION, "Bearer token.invalido.firma")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectBody().jsonPath("$.codigo").isEqualTo("no_autenticado");
	}

	@ParameterizedTest
	@ValueSource(strings = { "POST", "PUT", "PATCH", "DELETE" })
	void otroMetodoResponde405(String metodo) {
		conSesion().method(HttpMethod.valueOf(metodo)).uri("/filtros")
				.exchange()
				.expectStatus().isEqualTo(405)
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody().jsonPath("$.codigo").isEqualTo("metodo_no_permitido");
	}
}
