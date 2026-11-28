package ups.psn.jcr.salud;

import static org.mockito.Mockito.when;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webflux.test.autoconfigure.WebFluxTest;
import org.springframework.context.annotation.Import;
import org.springframework.security.oauth2.jwt.ReactiveJwtDecoder;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.reactive.server.WebTestClient;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.EscritorProblemas;
import ups.psn.jcr.comun.ManejadorErrores;
import ups.psn.jcr.config.SeguridadConfig;
import ups.psn.jcr.salud.dto.SaludRespuesta;

@WebFluxTest(SaludController.class)
@Import({ SeguridadConfig.class, EscritorProblemas.class, ManejadorErrores.class })
class SaludControllerTest {

	@Autowired
	WebTestClient cliente;

	@MockitoBean
	ReactiveJwtDecoder decodificador;

	@MockitoBean
	SaludService servicio;

	@Test
	void respondeOkSinTokenCuandoLaBaseResponde() {
		when(servicio.estado()).thenReturn(Mono.just(SaludRespuesta.de(true, true)));

		cliente.get().uri("/salud")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.estado").isEqualTo("ok")
				.jsonPath("$.baseDeDatos").isEqualTo("ok")
				.jsonPath("$.gpu").isEqualTo("ok");
	}

	@Test
	void respondeOkConGpuNoDisponibleCuandoSoloFallaLaGpu() {
		when(servicio.estado()).thenReturn(Mono.just(SaludRespuesta.de(true, false)));

		cliente.get().uri("/salud")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.estado").isEqualTo("ok")
				.jsonPath("$.baseDeDatos").isEqualTo("ok")
				.jsonPath("$.gpu").isEqualTo("no_disponible");
	}

	@Test
	void responde503CuandoLaBaseNoResponde() {
		when(servicio.estado()).thenReturn(Mono.just(SaludRespuesta.de(false, true)));

		cliente.get().uri("/salud")
				.exchange()
				.expectStatus().isEqualTo(503)
				.expectBody()
				.jsonPath("$.estado").isEqualTo("no_disponible")
				.jsonPath("$.baseDeDatos").isEqualTo("no_disponible")
				.jsonPath("$.gpu").isEqualTo("ok");
	}
}
