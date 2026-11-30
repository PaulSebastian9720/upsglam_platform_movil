package ups.psn.jcr.eventos;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;

import java.time.Duration;
import java.time.Instant;
import java.util.UUID;
import java.util.stream.IntStream;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import reactor.core.Disposable;
import reactor.core.publisher.Flux;
import reactor.test.StepVerifier;
import ups.psn.jcr.publicaciones.dto.AutorRespuesta;
import ups.psn.jcr.social.EventoSocial;
import ups.psn.jcr.social.dto.ComentarioRespuesta;

/** Filtrado por visibilidad y ciclo de vida de las suscripciones; sin red ni base de datos. */
class EmisorEventosSseTest {

	private static final UUID AUTOR = UUID.fromString("11111111-1111-4111-8111-111111111111");
	private static final UUID OTRO = UUID.fromString("22222222-2222-4222-8222-222222222222");
	private static final UUID PUBLICACION = UUID.fromString("44444444-4444-4444-8444-444444444444");

	private RelojDePrueba reloj;
	private EmisorEventosSse emisor;

	@BeforeEach
	void preparar() {
		reloj = new RelojDePrueba();
		emisor = nuevoEmisor(2, Duration.ofSeconds(5));
	}

	private EmisorEventosSse nuevoEmisor(int capacidad, Duration edadMaxima) {
		return new EmisorEventosSse(new EventosPropiedades(Duration.ofSeconds(25), capacidad, edadMaxima), reloj);
	}

	private static EventoSocial.MeGustaCambiado meGusta(boolean privada, long total) {
		return new EventoSocial.MeGustaCambiado(PUBLICACION, AUTOR, privada, total);
	}

	// Visibilidad ---------------------------------------------------------------------------------

	@Test
	void unaPublicacionPublicaLlegaATodosLosUsuarios() {
		var paraAutor = StepVerifier.create(emisor.flujo(AUTOR).take(1)).expectSubscription();
		var paraOtro = StepVerifier.create(emisor.flujo(OTRO).take(1)).expectSubscription();
		EventoSocial evento = meGusta(false, 3);

		var verificacionAutor = paraAutor.expectNext(evento).expectComplete().verifyLater();
		var verificacionOtro = paraOtro.expectNext(evento).expectComplete().verifyLater();
		emisor.emitir(evento);

		verificacionAutor.verify(Duration.ofSeconds(2));
		verificacionOtro.verify(Duration.ofSeconds(2));
	}

	@Test
	void unaPublicacionPrivadaSoloLlegaASuAutor() {
		EventoSocial privado = meGusta(true, 1);
		EventoSocial publico = meGusta(false, 2);

		var paraAutor = StepVerifier.create(emisor.flujo(AUTOR).take(2)).expectSubscription()
				.expectNext(privado, publico).expectComplete().verifyLater();
		// El otro usuario solo ve el evento público: el privado no le llega y el flujo sigue abierto.
		var paraOtro = StepVerifier.create(emisor.flujo(OTRO).take(1)).expectSubscription()
				.expectNext(publico).expectComplete().verifyLater();
		emisor.emitir(privado);
		emisor.emitir(publico);

		paraAutor.verify(Duration.ofSeconds(2));
		paraOtro.verify(Duration.ofSeconds(2));
	}

	@Test
	void losTresTiposDeEventoSigueLaMismaRegla() {
		ComentarioRespuesta comentario = new ComentarioRespuesta(UUID.randomUUID().toString(),
				new AutorRespuesta(AUTOR.toString(), "autor", null), "[prueba] hola", Instant.parse("2026-11-28T15:00:00Z"));
		EventoSocial creado = new EventoSocial.ComentarioCreado(PUBLICACION, AUTOR, true, 1, comentario);
		EventoSocial eliminado = new EventoSocial.ComentarioEliminado(PUBLICACION, AUTOR, true, 0, UUID.randomUUID());
		EventoSocial final_ = meGusta(false, 9);

		var paraOtro = StepVerifier.create(emisor.flujo(OTRO).take(1)).expectSubscription()
				.expectNext(final_).expectComplete().verifyLater();
		var paraAutor = StepVerifier.create(emisor.flujo(AUTOR).take(3)).expectSubscription()
				.expectNext(creado, eliminado, final_).expectComplete().verifyLater();
		emisor.emitir(creado);
		emisor.emitir(eliminado);
		emisor.emitir(final_);

		paraOtro.verify(Duration.ofSeconds(2));
		paraAutor.verify(Duration.ofSeconds(2));
	}

	@ParameterizedTest(name = "privada={0}, destinatario autor={1} -> visible={2}")
	@CsvSource({ "false,true,true", "false,false,true", "true,true,true", "true,false,false" })
	void reglaDeVisibilidad(boolean privada, boolean esAutor, boolean visible) {
		assertThat(EmisorEventosSse.esVisiblePara(meGusta(privada, 1), esAutor ? AUTOR : OTRO)).isEqualTo(visible);
	}

	@ParameterizedTest(name = "publicación nueva privada={0}, destinatario autor={1} -> visible={2}")
	@CsvSource({ "false,true,false", "false,false,true", "true,true,false", "true,false,false" })
	void unaPublicacionNuevaSoloSeEntregaALosDemasUsuariosYSiEsPublica(boolean privada, boolean esAutor,
			boolean visible) {
		EventoSocial nueva = new EventoSocial.PublicacionCreada(PUBLICACION, AUTOR, privada);
		assertThat(EmisorEventosSse.esVisiblePara(nueva, esAutor ? AUTOR : OTRO)).isEqualTo(visible);
	}

	@Test
	void quienSeSuscribeDespuesNoRecibeLosEventosAnteriores() {
		// Una publicación pública que luego pasa a privada: lo ya emitido no se retiene ni se reenvía.
		emisor.emitir(meGusta(false, 7));

		StepVerifier.create(emisor.flujo(OTRO))
				.expectSubscription()
				.expectNoEvent(Duration.ofMillis(150))
				.thenCancel()
				.verify(Duration.ofSeconds(2));
	}

	// Clientes lentos -----------------------------------------------------------------------------

	@Test
	void unClienteLentoSoloConservaLosEventosMasRecientes() {
		StepVerifier.create(emisor.flujo(OTRO), 0)
				.expectSubscription()
				.then(() -> IntStream.rangeClosed(1, 5).forEach(n -> emisor.emitir(meGusta(false, n))))
				.thenRequest(10)
				.expectNext(meGusta(false, 4), meGusta(false, 5))
				.thenCancel()
				.verify(Duration.ofSeconds(2));
	}

	@Test
	void unEventoRetenidoMasTiempoDelPermitidoSeDescarta() {
		StepVerifier.create(emisor.flujo(OTRO), 0)
				.expectSubscription()
				.then(() -> emisor.emitir(meGusta(false, 1)))
				.then(() -> reloj.avanzar(Duration.ofSeconds(6)))
				.then(() -> emisor.emitir(meGusta(false, 2)))
				.thenRequest(10)
				.expectNext(meGusta(false, 2))
				.thenCancel()
				.verify(Duration.ofSeconds(2));
	}

	@Test
	void unEventoJustoEnElLimiteDeEdadSeEntrega() {
		StepVerifier.create(emisor.flujo(OTRO), 0)
				.expectSubscription()
				.then(() -> emisor.emitir(meGusta(false, 1)))
				.then(() -> reloj.avanzar(Duration.ofSeconds(5)))
				.thenRequest(1)
				.expectNext(meGusta(false, 1))
				.thenCancel()
				.verify(Duration.ofSeconds(2));
	}

	// Ciclo de vida -------------------------------------------------------------------------------

	@Test
	void cancelarLaSuscripcionLaRetiraDelFlujo() {
		assertThat(emisor.suscriptores()).isZero();

		Disposable primera = emisor.flujo(AUTOR).subscribe();
		Disposable segunda = emisor.flujo(OTRO).subscribe();
		assertThat(emisor.suscriptores()).isEqualTo(2);

		primera.dispose();
		assertThat(emisor.suscriptores()).isEqualTo(1);
		segunda.dispose();
		assertThat(emisor.suscriptores()).isZero();
	}

	@Test
	void muchasConexionesAbiertasYCerradasNoDejanSuscriptores() {
		for (int ronda = 0; ronda < 50; ronda++) {
			Flux<?> conexion = emisor.flujo(AUTOR);
			Disposable suscripcion = conexion.subscribe();
			emisor.emitir(meGusta(false, ronda));
			suscripcion.dispose();
		}
		assertThat(emisor.suscriptores()).isZero();
	}

	@Test
	void cerrarCompletaLasConexionesAbiertas() {
		var verificacion = StepVerifier.create(emisor.flujo(AUTOR)).expectSubscription().expectComplete()
				.verifyLater();

		emisor.cerrar();

		verificacion.verify(Duration.ofSeconds(2));
		assertThat(emisor.suscriptores()).isZero();
	}

	@Test
	void emitirNuncaLanzaExcepciones() {
		assertThatCode(() -> emisor.emitir(meGusta(false, 1))).doesNotThrowAnyException();
		emisor.cerrar();
		assertThatCode(() -> emisor.emitir(meGusta(false, 2))).doesNotThrowAnyException();
	}

	@Test
	void emisionesConcurrentesLlegaTodasALosSuscriptoresQueConsumen() throws InterruptedException {
		EmisorEventosSse amplio = nuevoEmisor(1000, Duration.ofSeconds(5));
		var recibidos = new java.util.concurrent.atomic.AtomicInteger();
		Disposable suscripcion = amplio.flujo(OTRO).subscribe(evento -> recibidos.incrementAndGet());
		int hilos = 8;
		int porHilo = 100;
		var terminado = new java.util.concurrent.CountDownLatch(hilos);
		for (int h = 0; h < hilos; h++) {
			Thread.ofPlatform().start(() -> {
				for (int n = 0; n < porHilo; n++) {
					amplio.emitir(meGusta(false, n));
				}
				terminado.countDown();
			});
		}
		assertThat(terminado.await(5, java.util.concurrent.TimeUnit.SECONDS)).isTrue();
		suscripcion.dispose();

		assertThat(recibidos.get()).isEqualTo(hilos * porHilo);
		assertThat(amplio.suscriptores()).isZero();
	}
}
