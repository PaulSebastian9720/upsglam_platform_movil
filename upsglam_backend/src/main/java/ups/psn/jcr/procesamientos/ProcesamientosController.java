package ups.psn.jcr.procesamientos;

import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.codec.multipart.PartEvent;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.Subidas;
import ups.psn.jcr.procesamientos.dto.ProcesamientoRespuesta;

@RestController
public class ProcesamientosController {

	private final ProcesamientosService servicio;

	public ProcesamientosController(ProcesamientosService servicio) {
		this.servicio = servicio;
	}

	/**
	 * Aplica un filtro a la imagen de la parte {@code imagen}. El formulario se lee en flujo y en
	 * memoria, sin archivos temporales, con el límite de 25 MB. La medición de {@code ms_total_api}
	 * empieza al recibir la petición.
	 */
	@PostMapping(path = "/procesamientos", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
	@ResponseStatus(HttpStatus.CREATED)
	public Mono<ProcesamientoRespuesta> procesar(@AuthenticationPrincipal Jwt jwt,
			@RequestBody Flux<PartEvent> partes) {
		long inicio = System.nanoTime();
		UUID actor = actor(jwt);
		return Subidas.leerFormulario(partes, "imagen", ProcesamientosService.IMAGEN_MAXIMO_BYTES)
				.flatMap(formulario -> servicio.procesar(actor, formulario.archivo(), formulario.campos(), inicio));
	}

	/** El usuario siempre sale del claim {@code sub}, nunca de la petición. */
	private static UUID actor(Jwt jwt) {
		return UUID.fromString(jwt.getSubject());
	}
}
