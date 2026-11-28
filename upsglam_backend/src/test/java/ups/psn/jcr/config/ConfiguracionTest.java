package ups.psn.jcr.config;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webtestclient.autoconfigure.AutoConfigureWebTestClient;
import org.springframework.core.env.Environment;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.reactive.server.WebTestClient;

/** Arranca la aplicación completa con valores ficticios, sin Supabase. */
@SpringBootTest
@AutoConfigureWebTestClient
class ConfiguracionTest {

	@Autowired
	Environment entorno;

	@Autowired
	SeguridadPropiedades propiedades;

	@Autowired
	GpuPropiedades gpu;

	@Autowired
	WebTestClient cliente;

	@Test
	void elPoolDeR2dbcTieneComoMaximoCincoConexiones() {
		assertThat(entorno.getProperty("spring.r2dbc.pool.max-size", Integer.class)).isEqualTo(5);
	}

	@Test
	void laAudienciaEsAuthenticated() {
		assertThat(propiedades.audiencia()).isEqualTo("authenticated");
	}

	@Test
	void elServicioDeGpuUsaLocalhostPorDefectoYTiemposExplicitos() {
		assertThat(gpu.url()).isEqualTo("http://localhost:8000");
		assertThat(gpu.tiempoConexion()).isEqualTo(Duration.ofSeconds(2));
		assertThat(gpu.tiempoSalud()).isEqualTo(Duration.ofSeconds(3));
	}

	@Test
	void elPrefijoDeRutasEsApi() {
		assertThat(entorno.getProperty("spring.webflux.base-path")).isEqualTo("/api");
	}

	@Test
	void unTokenQueNoEsUnJwtSeRechazaConProblemDetail() {
		cliente.get().uri("/api/yo")
				.header(HttpHeaders.AUTHORIZATION, "Bearer esto-no-es-un-jwt")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_autenticado");
	}

	@Test
	void sinTokenUnaRutaProtegidaResponde401() {
		cliente.get().uri("/api/yo")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_autenticado");
	}
}
