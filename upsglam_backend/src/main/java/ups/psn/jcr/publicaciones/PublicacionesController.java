package ups.psn.jcr.publicaciones;

import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.Pagina;
import ups.psn.jcr.publicaciones.dto.ActualizarPublicacionPeticion;
import ups.psn.jcr.publicaciones.dto.CrearPublicacionPeticion;
import ups.psn.jcr.publicaciones.dto.PublicacionRespuesta;

/**
 * Publicaciones. Los parámetros de las listas llegan como texto para que un valor inválido responda
 * 422 {@code campo_invalido} y no un error de conversión.
 */
@RestController
public class PublicacionesController {

	private final PublicacionesService servicio;

	public PublicacionesController(PublicacionesService servicio) {
		this.servicio = servicio;
	}

	@PostMapping("/publicaciones")
	@ResponseStatus(HttpStatus.CREATED)
	public Mono<PublicacionRespuesta> publicar(@AuthenticationPrincipal Jwt jwt,
			@RequestBody CrearPublicacionPeticion peticion) {
		return servicio.publicar(actor(jwt), peticion);
	}

	/** Inicio: solo publicaciones públicas. */
	@GetMapping("/publicaciones")
	public Mono<Pagina<PublicacionRespuesta>> inicio(@AuthenticationPrincipal Jwt jwt,
			@RequestParam(name = "limite", required = false) String limite,
			@RequestParam(name = "cursor", required = false) String cursor) {
		return servicio.inicio(actor(jwt), limite, cursor);
	}

	@GetMapping("/usuarios/{id}/publicaciones")
	public Mono<Pagina<PublicacionRespuesta>> deUsuario(@AuthenticationPrincipal Jwt jwt,
			@PathVariable("id") String id, @RequestParam(name = "limite", required = false) String limite,
			@RequestParam(name = "cursor", required = false) String cursor) {
		return servicio.deUsuario(actor(jwt), id, limite, cursor);
	}

	@GetMapping("/publicaciones/{id}")
	public Mono<PublicacionRespuesta> detalle(@AuthenticationPrincipal Jwt jwt, @PathVariable("id") String id) {
		return servicio.detalle(actor(jwt), id);
	}

	@PatchMapping("/publicaciones/{id}")
	public Mono<PublicacionRespuesta> actualizar(@AuthenticationPrincipal Jwt jwt, @PathVariable("id") String id,
			@RequestBody ActualizarPublicacionPeticion peticion) {
		return servicio.actualizar(actor(jwt), id, peticion);
	}

	@DeleteMapping("/publicaciones/{id}")
	@ResponseStatus(HttpStatus.NO_CONTENT)
	public Mono<Void> eliminar(@AuthenticationPrincipal Jwt jwt, @PathVariable("id") String id) {
		return servicio.eliminar(actor(jwt), id);
	}

	/** El usuario siempre sale del claim {@code sub}, nunca de la petición. */
	private static UUID actor(Jwt jwt) {
		return UUID.fromString(jwt.getSubject());
	}
}
