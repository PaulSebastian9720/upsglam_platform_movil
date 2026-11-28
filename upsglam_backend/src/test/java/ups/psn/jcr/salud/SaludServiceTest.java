package ups.psn.jcr.salud;

import static org.mockito.Mockito.RETURNS_DEEP_STUBS;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import java.time.Duration;
import java.util.Map;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.r2dbc.core.DatabaseClient;
import reactor.core.publisher.Mono;
import reactor.test.StepVerifier;
import ups.psn.jcr.integracion.ClienteGpu;
import ups.psn.jcr.salud.dto.SaludRespuesta;

class SaludServiceTest {

	private final DatabaseClient baseDeDatos = mock(DatabaseClient.class, RETURNS_DEEP_STUBS);
	private final ClienteGpu clienteGpu = mock(ClienteGpu.class);
	private final SaludService servicio = new SaludService(baseDeDatos, clienteGpu);

	@BeforeEach
	void gpuDisponible() {
		when(clienteGpu.disponible()).thenReturn(Mono.just(true));
	}

	@Test
	void informaOkCuandoLaBaseResponde() {
		when(baseDeDatos.sql("SELECT 1").fetch().first()).thenReturn(Mono.just(Map.of("?column?", 1)));

		StepVerifier.create(servicio.estado())
				.expectNext(new SaludRespuesta("ok", "ok", "ok"))
				.verifyComplete();
	}

	@Test
	void informaNoDisponibleCuandoLaBaseFalla() {
		when(baseDeDatos.sql("SELECT 1").fetch().first()).thenReturn(Mono.error(new IllegalStateException("sin conexión")));

		StepVerifier.create(servicio.estado())
				.expectNext(new SaludRespuesta("no_disponible", "no_disponible", "ok"))
				.verifyComplete();
	}

	@Test
	void informaNoDisponibleCuandoLaBaseNoDevuelveFilas() {
		when(baseDeDatos.sql("SELECT 1").fetch().first()).thenReturn(Mono.empty());

		StepVerifier.create(servicio.estado())
				.expectNext(new SaludRespuesta("no_disponible", "no_disponible", "ok"))
				.verifyComplete();
	}

	@Test
	void informaNoDisponibleCuandoLaBaseTardaDemasiado() {
		when(baseDeDatos.sql("SELECT 1").fetch().first()).thenReturn(Mono.never());

		StepVerifier.withVirtualTime(servicio::estado)
				.thenAwait(Duration.ofSeconds(4))
				.expectNext(new SaludRespuesta("no_disponible", "no_disponible", "ok"))
				.verifyComplete();
	}

	@Test
	void informaGpuNoDisponibleSinAfectarElEstadoGeneral() {
		when(baseDeDatos.sql("SELECT 1").fetch().first()).thenReturn(Mono.just(Map.of("?column?", 1)));
		when(clienteGpu.disponible()).thenReturn(Mono.just(false));

		StepVerifier.create(servicio.estado())
				.expectNext(new SaludRespuesta("ok", "ok", "no_disponible"))
				.verifyComplete();
	}

	@Test
	void informaTodoNoDisponibleCuandoFallanLaBaseYLaGpu() {
		when(baseDeDatos.sql("SELECT 1").fetch().first()).thenReturn(Mono.error(new IllegalStateException("sin conexión")));
		when(clienteGpu.disponible()).thenReturn(Mono.just(false));

		StepVerifier.create(servicio.estado())
				.expectNext(new SaludRespuesta("no_disponible", "no_disponible", "no_disponible"))
				.verifyComplete();
	}
}
