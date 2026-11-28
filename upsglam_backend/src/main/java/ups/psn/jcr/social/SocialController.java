package ups.psn.jcr.social;

import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.Pagina;
import ups.psn.jcr.social.dto.ComentarioRespuesta;
import ups.psn.jcr.social.dto.CrearComentarioPeticion;
import ups.psn.jcr.social.dto.MeGustaRespuesta;

/**
 * Me gusta y comentarios. Los parámetros de las listas llegan como texto para que un valor inválido
 * responda 422 {@code campo_invalido} y no un error de conversión.
 */
@RestController
public class SocialController {

	private final SocialService servicio;

	public SocialController(SocialService servicio) {
		this.servicio = servicio;
	}

	@PutMapping("/publicaciones/{id}/me-gusta")
	public Mono<MeGustaRespuesta> darMeGusta(@AuthenticationPrincipal Jwt jwt, @PathVariable("id") String id) {
		return servicio.darMeGusta(actor(jwt), id);
	}

	@DeleteMapping("/publicaciones/{id}/me-gusta")
	public Mono<MeGustaRespuesta> quitarMeGusta(@AuthenticationPrincipal Jwt jwt, @PathVariable("id") String id) {
		return servicio.quitarMeGusta(actor(jwt), id);
	}

	@GetMapping("/publicaciones/{id}/comentarios")
	public Mono<Pagina<ComentarioRespuesta>> comentarios(@AuthenticationPrincipal Jwt jwt,
			@PathVariable("id") String id, @RequestParam(name = "limite", required = false) String limite,
			@RequestParam(name = "cursor", required = false) String cursor) {
		return servicio.comentarios(actor(jwt), id, limite, cursor);
	}

	@PostMapping("/publicaciones/{id}/comentarios")
	@ResponseStatus(HttpStatus.CREATED)
	public Mono<ComentarioRespuesta> comentar(@AuthenticationPrincipal Jwt jwt, @PathVariable("id") String id,
			@RequestBody CrearComentarioPeticion peticion) {
		return servicio.comentar(actor(jwt), id, peticion);
	}

	@DeleteMapping("/comentarios/{id}")
	@ResponseStatus(HttpStatus.NO_CONTENT)
	public Mono<Void> eliminarComentario(@AuthenticationPrincipal Jwt jwt, @PathVariable("id") String id) {
		return servicio.eliminarComentario(actor(jwt), id);
	}

	/** El usuario siempre sale del claim {@code sub}, nunca de la petición. */
	private static UUID actor(Jwt jwt) {
		return UUID.fromString(jwt.getSubject());
	}
}
