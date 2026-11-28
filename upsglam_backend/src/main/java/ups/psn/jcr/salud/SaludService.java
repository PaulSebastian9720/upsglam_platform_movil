package ups.psn.jcr.salud;

import java.time.Duration;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.r2dbc.core.DatabaseClient;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Mono;
import ups.psn.jcr.integracion.ClienteGpu;
import ups.psn.jcr.salud.dto.SaludRespuesta;

@Service
public class SaludService {

	private static final Logger registro = LoggerFactory.getLogger(SaludService.class);
	private static final Duration TIEMPO_MAXIMO = Duration.ofSeconds(3);

	private final DatabaseClient baseDeDatos;
	private final ClienteGpu clienteGpu;

	public SaludService(DatabaseClient baseDeDatos, ClienteGpu clienteGpu) {
		this.baseDeDatos = baseDeDatos;
		this.clienteGpu = clienteGpu;
	}

	/**
	 * Consulta la base y el servicio de GPU a la vez. Cualquier falla o demora de uno de ellos se
	 * informa como no disponible, sin afectar al otro.
	 */
	public Mono<SaludRespuesta> estado() {
		return Mono.zip(baseDeDatosDisponible(), clienteGpu.disponible())
				.map(estados -> SaludRespuesta.de(estados.getT1(), estados.getT2()));
	}

	private Mono<Boolean> baseDeDatosDisponible() {
		return baseDeDatos.sql("SELECT 1")
				.fetch()
				.first()
				.timeout(TIEMPO_MAXIMO)
				.map(fila -> true)
				.defaultIfEmpty(false)
				.onErrorResume(error -> {
					registro.warn("La base de datos no responde: {}", error.getClass().getSimpleName());
					return Mono.just(false);
				});
	}
}
