package ups.psn.jcr.eventos;

import java.util.UUID;
import java.util.concurrent.atomic.AtomicInteger;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.codec.ServerSentEvent;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Flux;
import ups.psn.jcr.eventos.dto.ComentarioEliminadoEvento;
import ups.psn.jcr.eventos.dto.ComentarioNuevoEvento;
import ups.psn.jcr.eventos.dto.MeGustaEvento;
import ups.psn.jcr.eventos.dto.PublicacionNuevaEvento;
import ups.psn.jcr.social.EventoSocial;

/**
 * Arma el flujo SSE de una conexión: los eventos visibles para el usuario, con los nombres y los
 * datos de api.md §10, más un comentario SSE al abrir y otro cada intervalo de mantenimiento.
 */
@Service
public class EventosService {

	private static final Logger registro = LoggerFactory.getLogger(EventosService.class);

	private final EmisorEventosSse emisor;
	private final EventosPropiedades propiedades;
	private final AtomicInteger abiertas = new AtomicInteger();

	public EventosService(EmisorEventosSse emisor, EventosPropiedades propiedades) {
		this.emisor = emisor;
		this.propiedades = propiedades;
	}

	public Flux<ServerSentEvent<Object>> suscribir(UUID usuario) {
		Flux<ServerSentEvent<Object>> eventos = emisor.flujo(usuario).map(EventosService::aSse);
		// Sin demanda del cliente, un aviso de mantenimiento se descarta en lugar de cerrar la conexión.
		Flux<ServerSentEvent<Object>> mantenimiento = Flux.interval(propiedades.mantenimiento())
				.onBackpressureDrop()
				.map(tic -> comentario("mantenimiento"))
				// El primer comentario confirma al cliente que la conexión ya está suscrita.
				.startWith(comentario("conectado"));
		// Los eventos se suscriben primero: cuando el cliente recibe "conectado", ya recibe eventos.
		return Flux.merge(eventos, mantenimiento)
				// El mantenimiento no termina por sí solo: al detener la aplicación se cierra la conexión.
				.takeUntilOther(emisor.cierre())
				.doOnSubscribe(suscripcion -> registro.debug("Conexión de eventos abierta ({} activas)",
						abiertas.incrementAndGet()))
				.doFinally(senal -> registro.debug("Conexión de eventos cerrada por {} ({} activas)", senal,
						abiertas.decrementAndGet()));
	}

	/** Conexiones de eventos abiertas en este momento. */
	public int conexionesAbiertas() {
		return abiertas.get();
	}

	static ServerSentEvent<Object> aSse(EventoSocial evento) {
		String publicacion = evento.publicacionId().toString();
		return switch (evento) {
			case EventoSocial.MeGustaCambiado e -> evento("me_gusta", new MeGustaEvento(publicacion, e.meGusta()));
			case EventoSocial.ComentarioCreado e -> evento("comentario_nuevo",
					new ComentarioNuevoEvento(publicacion, e.comentarios(), e.comentario()));
			case EventoSocial.PublicacionCreada e -> evento("publicacion_nueva",
					new PublicacionNuevaEvento(publicacion, e.autorPublicacion().toString()));
			case EventoSocial.ComentarioEliminado e -> evento("comentario_eliminado",
					new ComentarioEliminadoEvento(publicacion, e.comentarios(), e.comentarioId().toString()));
		};
	}

	private static ServerSentEvent<Object> evento(String nombre, Object datos) {
		return ServerSentEvent.builder().event(nombre).data(datos).build();
	}

	private static ServerSentEvent<Object> comentario(String texto) {
		return ServerSentEvent.builder().comment(texto).build();
	}
}
