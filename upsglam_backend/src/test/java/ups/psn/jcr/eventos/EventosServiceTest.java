package ups.psn.jcr.eventos;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.time.Instant;
import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.codec.ServerSentEvent;
import reactor.test.StepVerifier;
import ups.psn.jcr.eventos.dto.ComentarioEliminadoEvento;
import ups.psn.jcr.eventos.dto.ComentarioNuevoEvento;
import ups.psn.jcr.eventos.dto.MeGustaEvento;
import ups.psn.jcr.eventos.dto.PublicacionNuevaEvento;
import ups.psn.jcr.publicaciones.dto.AutorRespuesta;
import ups.psn.jcr.social.EventoSocial;
import ups.psn.jcr.social.dto.ComentarioRespuesta;

/** Nombres y datos de los eventos SSE, comentarios de mantenimiento y cierre de conexiones. */
class EventosServiceTest {

	private static final UUID AUTOR = UUID.fromString("11111111-1111-4111-8111-111111111111");
	private static final UUID OTRO = UUID.fromString("22222222-2222-4222-8222-222222222222");
	private static final UUID PUBLICACION = UUID.fromString("44444444-4444-4444-8444-444444444444");
	private static final UUID COMENTARIO = UUID.fromString("55555555-5555-4555-8555-555555555555");

	private EmisorEventosSse emisor;
	private EventosService servicio;

	@BeforeEach
	void preparar() {
		EventosPropiedades propiedades = new EventosPropiedades(Duration.ofSeconds(25), 16, Duration.ofSeconds(5));
		emisor = new EmisorEventosSse(propiedades, new RelojDePrueba());
		servicio = new EventosService(emisor, propiedades);
	}

	private static ComentarioRespuesta comentario() {
		return new ComentarioRespuesta(COMENTARIO.toString(), new AutorRespuesta(OTRO.toString(), "paul_s", null),
				"[prueba] Muy buena foto", Instant.parse("2026-11-25T15:04:05Z"));
	}

	@Test
	void alAbrirLaConexionEnviaUnComentarioYYaEstaSuscrita() {
		StepVerifier.create(servicio.suscribir(OTRO))
				.assertNext(sse -> {
					assertThat(sse.comment()).isEqualTo("conectado");
					assertThat(sse.event()).isNull();
					assertThat(sse.data()).isNull();
					// Con el comentario ya recibido, el cliente está suscrito al flujo de eventos.
					assertThat(emisor.suscriptores()).isEqualTo(1);
				})
				.thenCancel()
				.verify(Duration.ofSeconds(2));
	}

	@Test
	void unMeGustaSeEnviaComoMeGustaSinMeGustaMio() {
		StepVerifier.create(servicio.suscribir(OTRO).skip(1))
				.then(() -> emisor.emitir(new EventoSocial.MeGustaCambiado(PUBLICACION, AUTOR, false, 12)))
				.assertNext(sse -> {
					assertThat(sse.event()).isEqualTo("me_gusta");
					assertThat(sse.data()).isEqualTo(new MeGustaEvento(PUBLICACION.toString(), 12));
				})
				.thenCancel()
				.verify(Duration.ofSeconds(2));
	}

	@Test
	void unComentarioNuevoSeEnviaConElComentarioYElTotal() {
		StepVerifier.create(servicio.suscribir(OTRO).skip(1))
				.then(() -> emisor.emitir(new EventoSocial.ComentarioCreado(PUBLICACION, AUTOR, false, 5, comentario())))
				.assertNext(sse -> {
					assertThat(sse.event()).isEqualTo("comentario_nuevo");
					assertThat(sse.data()).isEqualTo(new ComentarioNuevoEvento(PUBLICACION.toString(), 5, comentario()));
				})
				.thenCancel()
				.verify(Duration.ofSeconds(2));
	}

	@Test
	void unComentarioEliminadoSeEnviaConSuIdYElTotal() {
		StepVerifier.create(servicio.suscribir(OTRO).skip(1))
				.then(() -> emisor.emitir(new EventoSocial.ComentarioEliminado(PUBLICACION, AUTOR, false, 4, COMENTARIO)))
				.assertNext(sse -> {
					assertThat(sse.event()).isEqualTo("comentario_eliminado");
					assertThat(sse.data()).isEqualTo(
							new ComentarioEliminadoEvento(PUBLICACION.toString(), 4, COMENTARIO.toString()));
				})
				.thenCancel()
				.verify(Duration.ofSeconds(2));
	}

	@Test
	void unaPublicacionNuevaSeEnviaSoloConSuIdYSuAutor() {
		StepVerifier.create(servicio.suscribir(OTRO).skip(1))
				.then(() -> emisor.emitir(new EventoSocial.PublicacionCreada(PUBLICACION, AUTOR, false)))
				.assertNext(sse -> {
					assertThat(sse.event()).isEqualTo("publicacion_nueva");
					assertThat(sse.data()).isEqualTo(new PublicacionNuevaEvento(PUBLICACION.toString(), AUTOR.toString()));
				})
				.thenCancel()
				.verify(Duration.ofSeconds(2));
	}

	@Test
	void unaPublicacionNuevaNoLlegaASuAutorPeroSiALosDemas() {
		var paraAutor = StepVerifier.create(servicio.suscribir(AUTOR).skip(1).take(1)).expectSubscription()
				.assertNext(sse -> assertThat(((MeGustaEvento) sse.data()).meGusta()).isEqualTo(9))
				.expectComplete().verifyLater();
		var paraOtro = StepVerifier.create(servicio.suscribir(OTRO).skip(1).take(2)).expectSubscription()
				.assertNext(sse -> assertThat(sse.event()).isEqualTo("publicacion_nueva"))
				.assertNext(sse -> assertThat(sse.event()).isEqualTo("me_gusta"))
				.expectComplete().verifyLater();

		emisor.emitir(new EventoSocial.PublicacionCreada(PUBLICACION, AUTOR, false));
		emisor.emitir(new EventoSocial.MeGustaCambiado(PUBLICACION, AUTOR, false, 9));

		paraAutor.verify(Duration.ofSeconds(2));
		paraOtro.verify(Duration.ofSeconds(2));
	}

	@Test
	void losEventosDeUnaPublicacionPrivadaSoloLlegaranASuAutor() {
		var paraOtro = StepVerifier.create(servicio.suscribir(OTRO).skip(1).take(1)).expectSubscription()
				.assertNext(sse -> assertThat(((MeGustaEvento) sse.data()).meGusta()).isEqualTo(2))
				.expectComplete().verifyLater();
		var paraAutor = StepVerifier.create(servicio.suscribir(AUTOR).skip(1).take(2)).expectSubscription()
				.assertNext(sse -> assertThat(((MeGustaEvento) sse.data()).meGusta()).isEqualTo(1))
				.assertNext(sse -> assertThat(((MeGustaEvento) sse.data()).meGusta()).isEqualTo(2))
				.expectComplete().verifyLater();

		emisor.emitir(new EventoSocial.MeGustaCambiado(PUBLICACION, AUTOR, true, 1));
		emisor.emitir(new EventoSocial.MeGustaCambiado(PUBLICACION, AUTOR, false, 2));

		paraOtro.verify(Duration.ofSeconds(2));
		paraAutor.verify(Duration.ofSeconds(2));
	}

	@Test
	void cadaIntervaloEnviaUnComentarioDeMantenimiento() {
		StepVerifier.withVirtualTime(() -> servicio.suscribir(OTRO))
				.expectSubscription()
				.assertNext(sse -> assertThat(sse.comment()).isEqualTo("conectado"))
				.expectNoEvent(Duration.ofSeconds(24))
				.thenAwait(Duration.ofSeconds(1))
				.assertNext(sse -> assertThat(sse.comment()).isEqualTo("mantenimiento"))
				.expectNoEvent(Duration.ofSeconds(24))
				.thenAwait(Duration.ofSeconds(1))
				.assertNext(sse -> assertThat(sse.comment()).isEqualTo("mantenimiento"))
				.thenCancel()
				.verify(Duration.ofSeconds(5));
	}

	@Test
	void cerrarLaConexionLiberaLaSuscripcionYElContador() {
		StepVerifier.create(servicio.suscribir(OTRO))
				.expectNextCount(1)
				.then(() -> {
					assertThat(emisor.suscriptores()).isEqualTo(1);
					assertThat(servicio.conexionesAbiertas()).isEqualTo(1);
				})
				.thenCancel()
				.verify(Duration.ofSeconds(2));

		assertThat(emisor.suscriptores()).isZero();
		assertThat(servicio.conexionesAbiertas()).isZero();
	}

	@Test
	void alCerrarElEmisorTerminanTodasLasConexiones() {
		var verificacion = StepVerifier.create(servicio.suscribir(OTRO)).expectNextCount(1).expectComplete()
				.verifyLater();

		emisor.cerrar();

		verificacion.verify(Duration.ofSeconds(2));
		assertThat(servicio.conexionesAbiertas()).isZero();
	}

	@Test
	void unSseSinDatosNiEventoSoloLlevaComentario() {
		ServerSentEvent<Object> sse = EventosService.aSse(new EventoSocial.MeGustaCambiado(PUBLICACION, AUTOR, false, 0));
		assertThat(sse.comment()).isNull();
		assertThat(sse.event()).isEqualTo("me_gusta");
	}
}
