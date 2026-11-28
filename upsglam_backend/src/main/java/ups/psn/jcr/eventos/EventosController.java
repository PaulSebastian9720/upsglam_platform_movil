package ups.psn.jcr.eventos;

import java.util.UUID;

import org.springframework.http.MediaType;
import org.springframework.http.codec.ServerSentEvent;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Flux;

/** Flujo de eventos en tiempo real (api.md §10). El usuario sale del claim {@code sub} del token. */
@RestController
public class EventosController {

	private final EventosService servicio;

	public EventosController(EventosService servicio) {
		this.servicio = servicio;
	}

	@GetMapping(path = "/eventos", produces = MediaType.TEXT_EVENT_STREAM_VALUE)
	public Flux<ServerSentEvent<Object>> eventos(@AuthenticationPrincipal Jwt jwt) {
		return servicio.suscribir(UUID.fromString(jwt.getSubject()));
	}
}
