package ups.psn.jcr.social;

import java.util.UUID;

import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.Pagina;
import ups.psn.jcr.perfiles.dto.PerfilRespuesta;

/**
 * Seguir, dejar de seguir y listas de seguidores y seguidos. Los parámetros de las listas llegan como
 * texto para que un valor inválido responda 422 {@code campo_invalido} y no un error de conversión.
 */
@RestController
public class SeguidoresController {

	private final SeguidoresService servicio;

	public SeguidoresController(SeguidoresService servicio) {
		this.servicio = servicio;
	}

	@PutMapping("/usuarios/{id}/seguir")
	public Mono<PerfilRespuesta> seguir(@AuthenticationPrincipal Jwt jwt, @PathVariable("id") String id) {
		return servicio.seguir(actor(jwt), id);
	}

	@DeleteMapping("/usuarios/{id}/seguir")
	public Mono<PerfilRespuesta> dejarDeSeguir(@AuthenticationPrincipal Jwt jwt, @PathVariable("id") String id) {
		return servicio.dejarDeSeguir(actor(jwt), id);
	}

	@GetMapping("/usuarios/{id}/seguidores")
	public Mono<Pagina<PerfilRespuesta>> seguidores(@AuthenticationPrincipal Jwt jwt, @PathVariable("id") String id,
			@RequestParam(name = "limite", required = false) String limite,
			@RequestParam(name = "cursor", required = false) String cursor) {
		return servicio.seguidores(actor(jwt), id, limite, cursor);
	}

	@GetMapping("/yo/seguidos")
	public Mono<Pagina<PerfilRespuesta>> seguidos(@AuthenticationPrincipal Jwt jwt,
			@RequestParam(name = "limite", required = false) String limite,
			@RequestParam(name = "cursor", required = false) String cursor) {
		return servicio.seguidos(actor(jwt), limite, cursor);
	}

	/** El usuario siempre sale del claim {@code sub}, nunca de la petición. */
	private static UUID actor(Jwt jwt) {
		return UUID.fromString(jwt.getSubject());
	}
}
