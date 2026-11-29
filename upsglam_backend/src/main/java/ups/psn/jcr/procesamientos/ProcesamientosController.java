package ups.psn.jcr.procesamientos;

import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.http.codec.multipart.PartEvent;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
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
	 * Aplica un filtro a la imagen de la parte {@code imagen} o, en su lugar, al original del
	 * procesamiento propio que indica la parte {@code originalDe}. El formulario se lee en flujo y en
	 * memoria, sin archivos temporales, con el límite de 25 MB. La medición de {@code ms_total_api}
	 * empieza al recibir la petición.
	 *
	 * <p>Responde 201 con el procesamiento creado, o 200 con el que ya existía cuando la solicitud
	 * repite un filtro y unos parámetros ya aplicados a ese original.
	 */
	@PostMapping(path = "/procesamientos", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
	public Mono<ResponseEntity<ProcesamientoRespuesta>> procesar(@AuthenticationPrincipal Jwt jwt,
			@RequestBody Flux<PartEvent> partes) {
		long inicio = System.nanoTime();
		UUID actor = actor(jwt);
		return Subidas.leerFormularioConArchivoOpcional(partes, "imagen", ProcesamientosService.IMAGEN_MAXIMO_BYTES)
				.flatMap(formulario -> servicio.atender(actor, formulario.archivo(), formulario.campos(), inicio))
				.map(resultado -> ResponseEntity
						.status(resultado.reutilizado() ? HttpStatus.OK : HttpStatus.CREATED)
						.body(resultado.procesamiento()));
	}

	/** El usuario siempre sale del claim {@code sub}, nunca de la petición. */
	private static UUID actor(Jwt jwt) {
		return UUID.fromString(jwt.getSubject());
	}
}
