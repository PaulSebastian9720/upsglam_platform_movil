package ups.psn.jcr.eventos;

import java.time.Duration;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Ajustes de la difusión en tiempo real.
 *
 * @param mantenimiento intervalo entre los comentarios SSE que mantienen abierta la conexión
 * @param capacidad     eventos que se retienen por conexión mientras el cliente no los consume; al
 *                      superarla se descarta el más antiguo
 * @param edadMaxima    antigüedad máxima con la que un evento retenido todavía se entrega; pasado ese
 *                      tiempo se descarta, de modo que un cliente lento no recibe cambios de una
 *                      publicación que pudo dejar de ser visible
 */
@ConfigurationProperties(prefix = "upsglam.eventos")
public record EventosPropiedades(Duration mantenimiento, Integer capacidad, Duration edadMaxima) {

	public EventosPropiedades {
		mantenimiento = mantenimiento == null ? Duration.ofSeconds(25) : mantenimiento;
		capacidad = capacidad == null ? 256 : capacidad;
		edadMaxima = edadMaxima == null ? Duration.ofSeconds(5) : edadMaxima;
		if (mantenimiento.isZero() || mantenimiento.isNegative()) {
			throw new IllegalArgumentException("upsglam.eventos.mantenimiento debe ser positivo");
		}
		if (capacidad < 1) {
			throw new IllegalArgumentException("upsglam.eventos.capacidad debe ser al menos 1");
		}
		if (edadMaxima.isZero() || edadMaxima.isNegative()) {
			throw new IllegalArgumentException("upsglam.eventos.edad-maxima debe ser positiva");
		}
	}
}
