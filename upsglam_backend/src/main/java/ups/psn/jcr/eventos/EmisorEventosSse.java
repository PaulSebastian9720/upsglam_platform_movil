package ups.psn.jcr.eventos;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.UUID;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.ApplicationListener;
import org.springframework.context.event.ContextClosedEvent;
import org.springframework.stereotype.Component;
import reactor.core.publisher.BufferOverflowStrategy;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;
import reactor.core.publisher.Sinks;
import ups.psn.jcr.social.EmisorEventosSociales;
import ups.psn.jcr.social.EventoSocial;

/**
 * Difusión en memoria de los cambios de me gusta y comentarios y de las publicaciones nuevas. Reemplaza al emisor por defecto de
 * {@code social/}: {@code SocialService} sigue llamando a {@link #emitir(EventoSocial)} una vez por
 * cambio, ya confirmado en la base de datos, y cada conexión de {@code GET /eventos} recibe su propio
 * {@link #flujo(UUID)} filtrado.
 *
 * <p>Un {@code Sinks.Many} multidifusión sin memoria reparte cada evento a las conexiones abiertas
 * en ese momento: quien se suscribe después no recibe los anteriores, de modo que un cambio de
 * privacidad posterior no expone nada ya emitido. Cada evento lleva la privacidad que tenía al
 * emitirse; la entrega es inmediata, y un cliente que no consume solo retiene un número acotado de
 * eventos durante un tiempo acotado (ver {@link EventosPropiedades}).
 *
 * <p>Emitir no bloquea ni lanza excepciones, y cancelar una suscripción la retira del flujo: no
 * quedan suscriptores colgados cuando el cliente cierra la conexión. Al empezar a detenerse la
 * aplicación se completan todas las conexiones, de modo que el apagado ordenado no espera a que
 * los clientes se desconecten.
 */
@Component
public class EmisorEventosSse implements EmisorEventosSociales, ApplicationListener<ContextClosedEvent> {

	private static final Logger registro = LoggerFactory.getLogger(EmisorEventosSse.class);

	/** Espera máxima de un hilo que coincide con otro emitiendo; la sección crítica dura microsegundos. */
	private static final Duration ESPERA_EMISION = Duration.ofMillis(100);

	private final Sinks.Many<Emitido> salida = Sinks.many().multicast().directBestEffort();
	private final Sinks.Empty<Void> cerrado = Sinks.empty();
	private final EventosPropiedades propiedades;
	private final Clock reloj;

	public EmisorEventosSse(EventosPropiedades propiedades, Clock reloj) {
		this.propiedades = propiedades;
		this.reloj = reloj;
	}

	@Override
	public void emitir(EventoSocial evento) {
		try {
			salida.emitNext(new Emitido(evento, reloj.instant()), Sinks.EmitFailureHandler.busyLooping(ESPERA_EMISION));
		}
		catch (RuntimeException e) {
			// Sin suscriptores o con el flujo ya cerrado no hay a quién entregar el evento.
			registro.debug("Evento {} de la publicación {} no emitido: {}", evento.getClass().getSimpleName(),
					evento.publicacionId(), e.getClass().getSimpleName());
		}
	}

	/**
	 * Eventos que {@code usuario} puede ver, desde el momento de la suscripción. Un evento de una
	 * publicación pública llega a todos; el de una privada, solo a su autor. El filtro se aplica con la
	 * privacidad del evento, sin consultar la base de datos.
	 */
	public Flux<EventoSocial> flujo(UUID usuario) {
		return salida.asFlux()
				.filter(emitido -> esVisiblePara(emitido.evento(), usuario))
				.onBackpressureBuffer(propiedades.capacidad(), BufferOverflowStrategy.DROP_OLDEST)
				// La edad se mide al entregar: un evento que esperó demasiado se descarta.
				.filter(emitido -> !caducado(emitido))
				.map(Emitido::evento);
	}

	/** Se completa cuando la aplicación se detiene; las conexiones abiertas terminan con él. */
	public Mono<Void> cierre() {
		return cerrado.asMono();
	}

	/** Conexiones suscritas en este momento. */
	public int suscriptores() {
		return salida.currentSubscriberCount();
	}

	/**
	 * Una publicación privada solo interesa a su autor; una pública, a cualquier usuario con sesión.
	 * Una publicación nueva es la excepción: se avisa a los demás usuarios y nunca a su autor.
	 */
	static boolean esVisiblePara(EventoSocial evento, UUID usuario) {
		if (evento instanceof EventoSocial.PublicacionCreada) {
			return !evento.privada() && !evento.autorPublicacion().equals(usuario);
		}
		return !evento.privada() || evento.autorPublicacion().equals(usuario);
	}

	private boolean caducado(Emitido emitido) {
		return Duration.between(emitido.instante(), reloj.instant()).compareTo(propiedades.edadMaxima()) > 0;
	}

	/**
	 * Cierra todas las conexiones en cuanto la aplicación empieza a detenerse. Debe ocurrir antes de la
	 * espera del apagado ordenado del servidor, que aguarda a las solicitudes activas y las
	 * conexiones de eventos nunca terminan por sí solas; un método {@code @PreDestroy} se ejecutaría
	 * después de esa espera. El evento de cierre del contexto se publica antes de detener ningún
	 * componente.
	 */
	@Override
	public void onApplicationEvent(ContextClosedEvent evento) {
		cerrar();
	}

	/** Completa el flujo de eventos y, con él, las conexiones abiertas. Se puede llamar más de una vez. */
	void cerrar() {
		salida.tryEmitComplete();
		cerrado.tryEmitEmpty();
	}

	private record Emitido(EventoSocial evento, Instant instante) {
	}
}
