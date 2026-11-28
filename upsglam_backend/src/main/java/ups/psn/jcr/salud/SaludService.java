package ups.psn.jcr.salud;

import java.time.Duration;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.r2dbc.core.DatabaseClient;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Mono;
import ups.psn.jcr.salud.dto.SaludRespuesta;

@Service
public class SaludService {

	private static final Logger registro = LoggerFactory.getLogger(SaludService.class);
	private static final Duration TIEMPO_MAXIMO = Duration.ofSeconds(3);

	private final DatabaseClient baseDeDatos;

	public SaludService(DatabaseClient baseDeDatos) {
		this.baseDeDatos = baseDeDatos;
	}

	/** Consulta la base con {@code SELECT 1}; cualquier falla o demora se informa como no disponible. */
	public Mono<SaludRespuesta> estado() {
		return baseDeDatos.sql("SELECT 1")
				.fetch()
				.first()
				.timeout(TIEMPO_MAXIMO)
				.map(fila -> true)
				.defaultIfEmpty(false)
				.onErrorResume(error -> {
					registro.warn("La base de datos no responde: {}", error.getClass().getSimpleName());
					return Mono.just(false);
				})
				.map(SaludRespuesta::de);
	}
}
