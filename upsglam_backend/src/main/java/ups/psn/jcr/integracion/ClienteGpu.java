package ups.psn.jcr.integracion;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.stereotype.Component;
import org.springframework.web.reactive.function.client.WebClient;
import reactor.core.publisher.Mono;
import ups.psn.jcr.config.GpuPropiedades;

/**
 * Cliente del servicio de GPU. Solo traduce las respuestas del servicio; qué se informa a la
 * aplicación lo decide quien lo usa.
 */
@Component
public class ClienteGpu {

	private static final Logger registro = LoggerFactory.getLogger(ClienteGpu.class);

	private final WebClient cliente;
	private final GpuPropiedades propiedades;

	public ClienteGpu(@Qualifier("clienteWebGpu") WebClient clienteWebGpu, GpuPropiedades propiedades) {
		this.cliente = clienteWebGpu;
		this.propiedades = propiedades;
	}

	/**
	 * Consulta {@code GET /api/salud} del servicio. Emite {@code true} solo si responde con un
	 * estado 2xx; un estado de error (503 sin GPU), un servicio inaccesible o una demora superior
	 * al tiempo de salud emiten {@code false}. Nunca termina con error.
	 */
	public Mono<Boolean> disponible() {
		return cliente.get().uri("/api/salud")
				.exchangeToMono(respuesta -> respuesta.releaseBody()
						.thenReturn(respuesta.statusCode().is2xxSuccessful()))
				.timeout(propiedades.tiempoSalud())
				.onErrorResume(error -> {
					registro.warn("El servicio de GPU no responde: {}", error.getClass().getSimpleName());
					return Mono.just(false);
				});
	}
}
