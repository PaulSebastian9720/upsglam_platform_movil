package ups.psn.jcr.perfiles;

import java.util.UUID;

import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Mono;
import ups.psn.jcr.perfiles.dto.ActualizarPerfilPeticion;
import ups.psn.jcr.perfiles.dto.DisponibleRespuesta;
import ups.psn.jcr.perfiles.dto.PerfilRespuesta;

@RestController
public class PerfilesController {

	private final PerfilesService servicio;

	public PerfilesController(PerfilesService servicio) {
		this.servicio = servicio;
	}

	/** Pública: se consulta antes del registro. El formato lo valida el servicio, con 422. */
	@GetMapping("/usuarios/disponible")
	public Mono<DisponibleRespuesta> disponible(@RequestParam(name = "usuario", required = false) String usuario) {
		return servicio.disponible(usuario);
	}

	@GetMapping("/yo")
	public Mono<PerfilRespuesta> perfilPropio(@AuthenticationPrincipal Jwt jwt) {
		return servicio.perfilPropio(actor(jwt));
	}

	@PatchMapping("/yo")
	public Mono<PerfilRespuesta> actualizar(@AuthenticationPrincipal Jwt jwt,
			@RequestBody ActualizarPerfilPeticion peticion) {
		return servicio.actualizar(actor(jwt), peticion);
	}

	@GetMapping("/usuarios/{id}")
	public Mono<PerfilRespuesta> perfil(@AuthenticationPrincipal Jwt jwt, @PathVariable("id") String id) {
		return servicio.perfilDe(id, actor(jwt));
	}

	/** El usuario siempre sale del claim {@code sub}, nunca de la petición. */
	private static UUID actor(Jwt jwt) {
		return UUID.fromString(jwt.getSubject());
	}
}
