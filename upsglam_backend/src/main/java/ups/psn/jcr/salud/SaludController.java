package ups.psn.jcr.salud;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Mono;
import ups.psn.jcr.salud.dto.SaludRespuesta;

@RestController
@RequestMapping("/salud")
public class SaludController {

	private final SaludService servicio;

	public SaludController(SaludService servicio) {
		this.servicio = servicio;
	}

	@GetMapping
	public Mono<ResponseEntity<SaludRespuesta>> salud() {
		return servicio.estado().map(respuesta -> ResponseEntity
				.status(SaludRespuesta.OK.equals(respuesta.estado()) ? HttpStatus.OK : HttpStatus.SERVICE_UNAVAILABLE)
				.body(respuesta));
	}
}
