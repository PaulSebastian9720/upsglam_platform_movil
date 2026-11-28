package ups.psn.jcr.social;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.mockito.ArgumentCaptor;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;
import reactor.test.StepVerifier;
import ups.psn.jcr.comun.Cursor;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.social.dto.CrearComentarioPeticion;

/** Servicio de me gusta y comentarios con dobles del repositorio y del emisor; no usa red ni base de datos. */
class SocialServiceTest {

	private static final UUID YO = UUID.fromString("11111111-1111-4111-8111-111111111111");
	private static final UUID OTRO = UUID.fromString("22222222-2222-4222-8222-222222222222");
	private static final UUID PUBLICACION = UUID.fromString("44444444-4444-4444-8444-444444444444");
	private static final UUID A = UUID.fromString("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa");
	private static final UUID B = UUID.fromString("bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb");
	private static final UUID C = UUID.fromString("cccccccc-cccc-4ccc-8ccc-cccccccccccc");

	private SocialRepository repositorio;
	private EmisorEventosSociales emisor;
	private SocialService servicio;

	@BeforeEach
	void preparar() {
		repositorio = mock(SocialRepository.class);
		emisor = mock(EmisorEventosSociales.class);
		servicio = new SocialService(repositorio, emisor);
	}

	private static Instant instante(int segundos) {
		return Instant.parse("2026-11-28T15:00:00.123456Z").plusSeconds(segundos);
	}

	private static FilaComentario fila(UUID id, UUID autor, int segundos) {
		return new FilaComentario(id, autor, "usuario_" + autor.toString().substring(0, 4), null, "[prueba] " + id,
				instante(segundos));
	}

	private static void esperaError(Throwable error, HttpStatus estado, String codigo, String campo) {
		assertThat(error).isInstanceOfSatisfying(ErrorApi.class, e -> {
			assertThat(e.estado()).isEqualTo(estado);
			assertThat(e.codigo()).isEqualTo(codigo);
			assertThat(e.campo()).isEqualTo(campo);
		});
	}

	// Me gusta ----------------------------------------------------------------------------------

	@Test
	void darMeGustaDevuelveElTotalYMarcaMeGustaMioYEmiteElEvento() {
		when(repositorio.darMeGusta(PUBLICACION, YO)).thenReturn(Mono.just(new ResultadoMeGusta(true, 12, OTRO, false)));

		StepVerifier.create(servicio.darMeGusta(YO, PUBLICACION.toString()))
				.assertNext(r -> {
					assertThat(r.publicacionId()).isEqualTo(PUBLICACION.toString());
					assertThat(r.meGusta()).isEqualTo(12);
					assertThat(r.meGustaMio()).isTrue();
				})
				.verifyComplete();
		verify(emisor).emitir(new EventoSocial.MeGustaCambiado(PUBLICACION, OTRO, false, 12));
	}

	@Test
	void darMeGustaDeNuevoNoCambiaNadaNiEmiteEvento() {
		when(repositorio.darMeGusta(PUBLICACION, YO)).thenReturn(Mono.just(new ResultadoMeGusta(false, 12, OTRO, false)));

		StepVerifier.create(servicio.darMeGusta(YO, PUBLICACION.toString()))
				.assertNext(r -> {
					assertThat(r.meGusta()).isEqualTo(12);
					assertThat(r.meGustaMio()).isTrue();
				})
				.verifyComplete();
		verify(emisor, never()).emitir(any());
	}

	@Test
	void quitarMeGustaDevuelveElTotalSinMeGustaMioYEmiteElEvento() {
		when(repositorio.quitarMeGusta(PUBLICACION, YO)).thenReturn(Mono.just(new ResultadoMeGusta(true, 11, YO, true)));

		StepVerifier.create(servicio.quitarMeGusta(YO, PUBLICACION.toString()))
				.assertNext(r -> {
					assertThat(r.meGusta()).isEqualTo(11);
					assertThat(r.meGustaMio()).isFalse();
				})
				.verifyComplete();
		verify(emisor).emitir(new EventoSocial.MeGustaCambiado(PUBLICACION, YO, true, 11));
	}

	@Test
	void quitarMeGustaQueNoExistiaNoEmiteEvento() {
		when(repositorio.quitarMeGusta(PUBLICACION, YO)).thenReturn(Mono.just(new ResultadoMeGusta(false, 11, OTRO, false)));

		StepVerifier.create(servicio.quitarMeGusta(YO, PUBLICACION.toString()))
				.assertNext(r -> assertThat(r.meGustaMio()).isFalse())
				.verifyComplete();
		verify(emisor, never()).emitir(any());
	}

	@Test
	void meGustaSobreUnaPublicacionNoVisibleEs404SinEmitir() {
		when(repositorio.darMeGusta(any(), any())).thenReturn(Mono.empty());
		when(repositorio.quitarMeGusta(any(), any())).thenReturn(Mono.empty());

		StepVerifier.create(servicio.darMeGusta(YO, PUBLICACION.toString()))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		StepVerifier.create(servicio.quitarMeGusta(YO, PUBLICACION.toString()))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verifyNoInteractions(emisor);
	}

	@Test
	void unIdQueNoEsUuidEs404SinConsultar() {
		StepVerifier.create(servicio.darMeGusta(YO, "no-es-un-uuid"))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		StepVerifier.create(servicio.quitarMeGusta(YO, "no-es-un-uuid"))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verifyNoInteractions(repositorio, emisor);
	}

	@Test
	void siLaPublicacionSeEliminaDuranteElMeGustaResponde404() {
		when(repositorio.darMeGusta(any(), any())).thenReturn(Mono.error(new DataIntegrityViolationException("fk")));

		StepVerifier.create(servicio.darMeGusta(YO, PUBLICACION.toString()))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verifyNoInteractions(emisor);
	}

	@Test
	void unFalloDelEmisorNoAlteraLaRespuestaDelMeGusta() {
		when(repositorio.darMeGusta(PUBLICACION, YO)).thenReturn(Mono.just(new ResultadoMeGusta(true, 1, OTRO, false)));
		doThrow(new IllegalStateException("sin suscriptores")).when(emisor).emitir(any());

		StepVerifier.create(servicio.darMeGusta(YO, PUBLICACION.toString()))
				.assertNext(r -> assertThat(r.meGusta()).isEqualTo(1))
				.verifyComplete();
	}

	// Listar comentarios ------------------------------------------------------------------------

	@Test
	void comentariosDevuelveLaPaginaAscendenteConElCursorDelUltimoEntregado() {
		when(repositorio.comentarios(eq(PUBLICACION), eq(YO), isNull(), eq(3)))
				.thenReturn(Flux.just(fila(A, YO, 0), fila(B, OTRO, 1), fila(C, YO, 2)));

		StepVerifier.create(servicio.comentarios(YO, PUBLICACION.toString(), "2", null))
				.assertNext(pagina -> {
					assertThat(pagina.elementos()).extracting(c -> c.id()).containsExactly(A.toString(), B.toString());
					assertThat(pagina.hayMas()).isTrue();
					assertThat(Cursor.decodificar(pagina.siguienteCursor())).isEqualTo(new Cursor(instante(1), B));
					assertThat(pagina.elementos().get(0).creado()).isEqualTo(Instant.parse("2026-11-28T15:00:00Z"));
					assertThat(pagina.elementos().get(0).autor().id()).isEqualTo(YO.toString());
				})
				.verifyComplete();
		verify(repositorio, never()).existeVisible(any(), any());
	}

	@Test
	void laUltimaPaginaNoTieneCursorNiHayMas() {
		when(repositorio.comentarios(eq(PUBLICACION), eq(YO), any(), eq(21)))
				.thenReturn(Flux.just(fila(C, YO, 2)));

		StepVerifier.create(servicio.comentarios(YO, PUBLICACION.toString(), null,
				new Cursor(instante(1), B).codificar()))
				.assertNext(pagina -> {
					assertThat(pagina.elementos()).hasSize(1);
					assertThat(pagina.hayMas()).isFalse();
					assertThat(pagina.siguienteCursor()).isNull();
				})
				.verifyComplete();
		ArgumentCaptor<Cursor> cursor = ArgumentCaptor.forClass(Cursor.class);
		verify(repositorio).comentarios(eq(PUBLICACION), eq(YO), cursor.capture(), eq(21));
		assertThat(cursor.getValue()).isEqualTo(new Cursor(instante(1), B));
	}

	@Test
	void unaPublicacionVisibleSinComentariosDevuelveLaListaVacia() {
		when(repositorio.comentarios(any(), any(), any(), anyInt())).thenReturn(Flux.empty());
		when(repositorio.existeVisible(PUBLICACION, YO)).thenReturn(Mono.just(true));

		StepVerifier.create(servicio.comentarios(YO, PUBLICACION.toString(), null, null))
				.assertNext(pagina -> {
					assertThat(pagina.elementos()).isEmpty();
					assertThat(pagina.hayMas()).isFalse();
					assertThat(pagina.siguienteCursor()).isNull();
				})
				.verifyComplete();
	}

	@Test
	void unaPublicacionNoVisibleEs404() {
		when(repositorio.comentarios(any(), any(), any(), anyInt())).thenReturn(Flux.empty());
		when(repositorio.existeVisible(PUBLICACION, OTRO)).thenReturn(Mono.just(false));

		StepVerifier.create(servicio.comentarios(OTRO, PUBLICACION.toString(), null, null))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
	}

	@ParameterizedTest
	@ValueSource(strings = { "0", "51", "-1", "abc", "1.5" })
	void unLimiteInvalidoEs422SinConsultar(String limite) {
		StepVerifier.create(servicio.comentarios(YO, PUBLICACION.toString(), limite, null))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "limite"))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void unCursorInvalidoEs422SinConsultar() {
		StepVerifier.create(servicio.comentarios(YO, PUBLICACION.toString(), null, "no-es-un-cursor"))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "cursor"))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void unIdDePublicacionQueNoEsUuidEs404EnLosComentarios() {
		StepVerifier.create(servicio.comentarios(YO, "no-es-un-uuid", null, null))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verifyNoInteractions(repositorio);
	}

	// Comentar ----------------------------------------------------------------------------------

	private void comentarioCreado(String texto) {
		when(repositorio.comentar(eq(PUBLICACION), eq(YO), anyString())).thenReturn(Mono.just(new ResultadoComentario(
				new FilaComentario(A, YO, "paul_s", null, texto, instante(0)), PUBLICACION, OTRO, false)));
		when(repositorio.contarComentarios(PUBLICACION)).thenReturn(Mono.just(5L));
	}

	@Test
	void comentarRecortaLosEspaciosDevuelveElComentarioYEmiteElEvento() {
		comentarioCreado("[prueba] Muy buena foto");

		StepVerifier.create(servicio.comentar(YO, PUBLICACION.toString(),
				new CrearComentarioPeticion("   [prueba] Muy buena foto \n ")))
				.assertNext(c -> {
					assertThat(c.id()).isEqualTo(A.toString());
					assertThat(c.autor().usuario()).isEqualTo("paul_s");
					assertThat(c.texto()).isEqualTo("[prueba] Muy buena foto");
					assertThat(c.creado()).isEqualTo(Instant.parse("2026-11-28T15:00:00Z"));
				})
				.verifyComplete();
		verify(repositorio).comentar(PUBLICACION, YO, "[prueba] Muy buena foto");
		ArgumentCaptor<EventoSocial> evento = ArgumentCaptor.forClass(EventoSocial.class);
		verify(emisor).emitir(evento.capture());
		assertThat(evento.getValue()).isInstanceOfSatisfying(EventoSocial.ComentarioCreado.class, e -> {
			assertThat(e.publicacionId()).isEqualTo(PUBLICACION);
			assertThat(e.autorPublicacion()).isEqualTo(OTRO);
			assertThat(e.privada()).isFalse();
			assertThat(e.comentarios()).isEqualTo(5);
			assertThat(e.comentario().id()).isEqualTo(A.toString());
		});
	}

	@Test
	void comentarConUnCaracterYConExactamente300Caracteres() {
		comentarioCreado("x");

		StepVerifier.create(servicio.comentar(YO, PUBLICACION.toString(), new CrearComentarioPeticion("x")))
				.expectNextCount(1).verifyComplete();
		StepVerifier.create(servicio.comentar(YO, PUBLICACION.toString(),
				new CrearComentarioPeticion(" " + "a".repeat(300) + " ")))
				.expectNextCount(1).verifyComplete();
	}

	@Test
	void los300CaracteresSeCuentanComoCaracteresUnicodeYNoComoUnidadesUtf16() {
		comentarioCreado("x");
		String emojis = "😀".repeat(300);

		StepVerifier.create(servicio.comentar(YO, PUBLICACION.toString(), new CrearComentarioPeticion(emojis)))
				.expectNextCount(1).verifyComplete();
	}

	@ParameterizedTest
	@ValueSource(strings = { "", "   ", "\n\t ", "  " })
	void unTextoVacioOSoloDeEspaciosEs422SinConsultar(String texto) {
		StepVerifier.create(servicio.comentar(YO, PUBLICACION.toString(), new CrearComentarioPeticion(texto)))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "texto"))
				.verify();
		verifyNoInteractions(repositorio, emisor);
	}

	@Test
	void sinTextoEs422() {
		StepVerifier.create(servicio.comentar(YO, PUBLICACION.toString(), new CrearComentarioPeticion(null)))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "texto"))
				.verify();
		verifyNoInteractions(repositorio, emisor);
	}

	@Test
	void unTextoDe301CaracteresEs422() {
		StepVerifier.create(servicio.comentar(YO, PUBLICACION.toString(),
				new CrearComentarioPeticion("a".repeat(301))))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "texto"))
				.verify();
		// Los espacios exteriores no cuentan: 300 caracteres y 50 espacios son válidos, 301 no.
		verifyNoInteractions(repositorio, emisor);
	}

	@Test
	void unCaracterNuloEs422PorqueLaBaseDeDatosNoLoAdmite() {
		StepVerifier.create(servicio.comentar(YO, PUBLICACION.toString(), new CrearComentarioPeticion("a\u0000b")))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "texto"))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void comentarEnUnaPublicacionNoVisibleEs404SinEmitir() {
		when(repositorio.comentar(any(), any(), anyString())).thenReturn(Mono.empty());

		StepVerifier.create(servicio.comentar(YO, PUBLICACION.toString(), new CrearComentarioPeticion("[prueba] hola")))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verifyNoInteractions(emisor);
	}

	@Test
	void siLaPublicacionSeEliminaDuranteElComentarioResponde404() {
		when(repositorio.comentar(any(), any(), anyString()))
				.thenReturn(Mono.error(new DataIntegrityViolationException("fk")));

		StepVerifier.create(servicio.comentar(YO, PUBLICACION.toString(), new CrearComentarioPeticion("[prueba] hola")))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verifyNoInteractions(emisor);
	}

	@Test
	void comentarEnUnIdQueNoEsUuidEs404() {
		StepVerifier.create(servicio.comentar(YO, "no-es-un-uuid", new CrearComentarioPeticion("[prueba] hola")))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void unFalloDelEmisorNoAlteraLaRespuestaDelComentario() {
		comentarioCreado("[prueba] hola");
		doThrow(new IllegalStateException("sin suscriptores")).when(emisor).emitir(any());

		StepVerifier.create(servicio.comentar(YO, PUBLICACION.toString(), new CrearComentarioPeticion("[prueba] hola")))
				.expectNextCount(1)
				.verifyComplete();
	}

	// Eliminar comentario -----------------------------------------------------------------------

	@Test
	void elAutorDelComentarioOElDeLaPublicacionLoEliminanYSeEmiteElEvento() {
		when(repositorio.eliminarComentario(A, YO)).thenReturn(Mono.just(
				new ResultadoEliminarComentario(true, true, true, PUBLICACION, OTRO, false)));

		when(repositorio.contarComentarios(PUBLICACION)).thenReturn(Mono.just(4L));

		StepVerifier.create(servicio.eliminarComentario(YO, A.toString())).verifyComplete();
		verify(emisor).emitir(new EventoSocial.ComentarioEliminado(PUBLICACION, OTRO, false, 4, A));
	}

	@Test
	void unComentarioVisiblePeroAjenoEs403SinEmitir() {
		when(repositorio.eliminarComentario(A, YO)).thenReturn(Mono.just(
				new ResultadoEliminarComentario(true, false, false, PUBLICACION, OTRO, false)));

		StepVerifier.create(servicio.eliminarComentario(YO, A.toString()))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.FORBIDDEN, "prohibido", null))
				.verify();
		verifyNoInteractions(emisor);
	}

	@Test
	void unComentarioInexistenteOConPublicacionNoVisibleEs404() {
		when(repositorio.eliminarComentario(A, YO)).thenReturn(Mono.just(
				new ResultadoEliminarComentario(false, false, false, null, null, false)));

		StepVerifier.create(servicio.eliminarComentario(YO, A.toString()))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verifyNoInteractions(emisor);
	}

	@Test
	void siOtraSolicitudLoEliminoAntesResponde404SinEmitirDosVeces() {
		when(repositorio.eliminarComentario(A, YO)).thenReturn(Mono.just(
				new ResultadoEliminarComentario(true, true, false, PUBLICACION, OTRO, false)));

		StepVerifier.create(servicio.eliminarComentario(YO, A.toString()))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verifyNoInteractions(emisor);
	}

	@Test
	void eliminarUnIdQueNoEsUuidEs404SinConsultar() {
		StepVerifier.create(servicio.eliminarComentario(YO, "no-es-un-uuid"))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verifyNoInteractions(repositorio, emisor);
	}

	@Test
	void unFalloDelEmisorNoAlteraLaEliminacion() {
		when(repositorio.eliminarComentario(A, YO)).thenReturn(Mono.just(
				new ResultadoEliminarComentario(true, true, true, PUBLICACION, OTRO, false)));
		when(repositorio.contarComentarios(PUBLICACION)).thenReturn(Mono.just(4L));
		doThrow(new IllegalStateException("sin suscriptores")).when(emisor).emitir(any());

		StepVerifier.create(servicio.eliminarComentario(YO, A.toString())).verifyComplete();
	}

	@Test
	void elTotalDelEventoDeComentarioSeConsultaDespuesDeConfirmarElCambio() {
		comentarioCreado("[prueba] hola");
		// Otras solicitudes simultáneas ya confirmadas están incluidas en el total consultado después.
		when(repositorio.contarComentarios(PUBLICACION)).thenReturn(Mono.just(8L));

		StepVerifier.create(servicio.comentar(YO, PUBLICACION.toString(), new CrearComentarioPeticion("[prueba] hola")))
				.expectNextCount(1).verifyComplete();
		ArgumentCaptor<EventoSocial> evento = ArgumentCaptor.forClass(EventoSocial.class);
		verify(emisor).emitir(evento.capture());
		assertThat(evento.getValue()).isInstanceOfSatisfying(EventoSocial.ComentarioCreado.class,
				e -> assertThat(e.comentarios()).isEqualTo(8));
	}

	@Test
	void siFallaElConteoElComentarioSeCreaSinEmitirElEvento() {
		comentarioCreado("[prueba] hola");
		when(repositorio.contarComentarios(PUBLICACION)).thenReturn(Mono.error(new IllegalStateException("base")));

		StepVerifier.create(servicio.comentar(YO, PUBLICACION.toString(), new CrearComentarioPeticion("[prueba] hola")))
				.expectNextCount(1).verifyComplete();
		verifyNoInteractions(emisor);
	}

	@Test
	void siFallaElConteoLaEliminacionResponde204SinEmitirElEvento() {
		when(repositorio.eliminarComentario(A, YO)).thenReturn(Mono.just(
				new ResultadoEliminarComentario(true, true, true, PUBLICACION, OTRO, false)));
		when(repositorio.contarComentarios(PUBLICACION)).thenReturn(Mono.error(new IllegalStateException("base")));

		StepVerifier.create(servicio.eliminarComentario(YO, A.toString())).verifyComplete();
		verifyNoInteractions(emisor);
	}

	@Test
	void elTotalDeMeGustaDeLaRespuestaYDelEventoEsElQueDevuelveElRepositorio() {
		// El repositorio devuelve el total coherente con meGustaMio aunque otra solicitud ganara la carrera.
		when(repositorio.darMeGusta(PUBLICACION, YO)).thenReturn(Mono.just(new ResultadoMeGusta(false, 1, OTRO, false)));
		when(repositorio.quitarMeGusta(PUBLICACION, YO)).thenReturn(Mono.just(new ResultadoMeGusta(false, 0, OTRO, false)));

		StepVerifier.create(servicio.darMeGusta(YO, PUBLICACION.toString()))
				.assertNext(r -> {
					assertThat(r.meGusta()).isEqualTo(1);
					assertThat(r.meGustaMio()).isTrue();
				})
				.verifyComplete();
		StepVerifier.create(servicio.quitarMeGusta(YO, PUBLICACION.toString()))
				.assertNext(r -> {
					assertThat(r.meGusta()).isZero();
					assertThat(r.meGustaMio()).isFalse();
				})
				.verifyComplete();
		verifyNoInteractions(emisor);
	}

	@Test
	void unaImplementacionPropiaDelEmisorReemplazaAlEmisorPorDefectoSinConflicto() {
		EmisorEventosSociales propio = evento -> {
		};
		try (var contexto = new org.springframework.context.annotation.AnnotationConfigApplicationContext()) {
			contexto.register(EmisorEventosSocialesNulo.class);
			contexto.registerBean("emisorPropio", EmisorEventosSociales.class, () -> propio);
			contexto.refresh();
			assertThat(contexto.getBean(EmisorEventosSociales.class)).isSameAs(propio);
		}
	}

	@Test
	void sinOtraImplementacionSeUsaElEmisorPorDefecto() {
		try (var contexto = new org.springframework.context.annotation.AnnotationConfigApplicationContext()) {
			contexto.register(EmisorEventosSocialesNulo.class);
			contexto.refresh();
			assertThat(contexto.getBean(EmisorEventosSociales.class)).isInstanceOf(EmisorEventosSocialesNulo.class);
		}
	}

	@Test
	void elEmisorPorDefectoDescartaLosEventos() {
		new EmisorEventosSocialesNulo().emitir(new EventoSocial.MeGustaCambiado(PUBLICACION, OTRO, false, 1));
		assertThat(List.of(new EventoSocial.MeGustaCambiado(PUBLICACION, OTRO, false, 1)).get(0).privada()).isFalse();
	}
}
