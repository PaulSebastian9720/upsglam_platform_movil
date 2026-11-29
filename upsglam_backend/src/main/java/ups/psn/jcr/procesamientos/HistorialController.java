package ups.psn.jcr.procesamientos;

import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.Pagina;
import ups.psn.jcr.procesamientos.dto.FotoRespuesta;
import ups.psn.jcr.procesamientos.dto.MetricasRespuesta;
import ups.psn.jcr.procesamientos.dto.ProcesamientoRespuesta;

/**
 * Historial de procesamientos del usuario del token. Los parámetros de la lista llegan como texto
 * para que un valor inválido responda 422 {@code campo_invalido} y no un error de conversión.
 */
@RestController
public class HistorialController {

	private final HistorialService servicio;

	public HistorialController(HistorialService servicio) {
		this.servicio = servicio;
	}

	@GetMapping("/historial")
	public Mono<Pagina<ProcesamientoRespuesta>> historial(@AuthenticationPrincipal Jwt jwt,
			@RequestParam(name = "limite", required = false) String limite,
			@RequestParam(name = "cursor", required = false) String cursor) {
		return servicio.historial(actor(jwt), limite, cursor);
	}

	/** El historial agrupado por foto: cada una con todos sus procesamientos. */
	@GetMapping("/historial/fotos")
	public Mono<Pagina<FotoRespuesta>> fotos(@AuthenticationPrincipal Jwt jwt,
			@RequestParam(name = "limite", required = false) String limite,
			@RequestParam(name = "cursor", required = false) String cursor) {
		return servicio.fotos(actor(jwt), limite, cursor);
	}

	/** La foto de un procesamiento, con todos sus procesamientos y la ficha técnica de GPU de cada uno. */
	@GetMapping("/procesamientos/{id}/foto")
	public Mono<FotoRespuesta> foto(@AuthenticationPrincipal Jwt jwt, @PathVariable("id") String id) {
		return servicio.foto(actor(jwt), id);
	}

	@GetMapping("/procesamientos/{id}")
	public Mono<ProcesamientoRespuesta> detalle(@AuthenticationPrincipal Jwt jwt, @PathVariable("id") String id) {
		return servicio.detalle(actor(jwt), id);
	}

	@GetMapping("/procesamientos/{id}/metricas")
	public Mono<MetricasRespuesta> metricas(@AuthenticationPrincipal Jwt jwt, @PathVariable("id") String id) {
		return servicio.metricas(actor(jwt), id);
	}

	@DeleteMapping("/procesamientos/{id}")
	@ResponseStatus(HttpStatus.NO_CONTENT)
	public Mono<Void> eliminar(@AuthenticationPrincipal Jwt jwt, @PathVariable("id") String id) {
		return servicio.eliminar(actor(jwt), id);
	}

	/** El usuario siempre sale del claim {@code sub}, nunca de la petición. */
	private static UUID actor(Jwt jwt) {
		return UUID.fromString(jwt.getSubject());
	}
}
