package ups.psn.jcr.publicaciones;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyBoolean;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.verifyNoMoreInteractions;
import static org.mockito.Mockito.when;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;
import reactor.test.StepVerifier;
import ups.psn.jcr.comun.Cursor;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.integracion.ClienteStorage;
import ups.psn.jcr.publicaciones.dto.ActualizarPublicacionPeticion;
import ups.psn.jcr.publicaciones.dto.CrearPublicacionPeticion;
import ups.psn.jcr.social.EmisorEventosSociales;
import ups.psn.jcr.social.EventoSocial;

/** Servicio de publicaciones con dobles del repositorio y de Storage; no usa red ni base de datos. */
class PublicacionesServiceTest {

	private static final UUID YO = UUID.fromString("11111111-1111-4111-8111-111111111111");
	private static final UUID OTRO = UUID.fromString("22222222-2222-4222-8222-222222222222");
	private static final UUID PROCESAMIENTO = UUID.fromString("33333333-3333-4333-8333-333333333333");
	private static final UUID A = UUID.fromString("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa");
	private static final UUID B = UUID.fromString("bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb");
	private static final UUID C = UUID.fromString("cccccccc-cccc-4ccc-8ccc-cccccccccccc");

	private PublicacionesRepository repositorio;
	private ClienteStorage storage;
	private EmisorEventosSociales emisor;
	private PublicacionesService servicio;

	@BeforeEach
	void preparar() {
		repositorio = mock(PublicacionesRepository.class);
		storage = mock(ClienteStorage.class);
		emisor = mock(EmisorEventosSociales.class);
		servicio = new PublicacionesService(repositorio, storage, emisor);
		when(storage.firmarUrl(anyString(), anyString())).thenAnswer(
				llamada -> Mono.just("https://firma/" + llamada.getArgument(0) + "/" + llamada.getArgument(1)));
		when(storage.eliminar(anyString(), any())).thenReturn(Mono.empty());
	}

	private static FilaPublicacion fila(UUID id, UUID autor, boolean privada, Instant creada) {
		return new FilaPublicacion(id, autor, "usuario_" + autor.toString().substring(0, 4), null,
				"resultados/" + autor + "/" + id + ".jpg", "media", "[prueba] texto", privada, creada, 3, true, 2);
	}

	private static Instant instante(int segundos) {
		return Instant.parse("2026-11-28T15:00:00.123456Z").plusSeconds(segundos);
	}

	private static CrearPublicacionPeticion crear(String procesamiento, String texto, Boolean privada) {
		return new CrearPublicacionPeticion(procesamiento, texto, privada);
	}

	private static void esperaError(Throwable error, HttpStatus estado, String codigo, String campo) {
		assertThat(error).isInstanceOfSatisfying(ErrorApi.class, e -> {
			assertThat(e.estado()).isEqualTo(estado);
			assertThat(e.codigo()).isEqualTo(codigo);
			assertThat(e.campo()).isEqualTo(campo);
		});
	}

	// Publicar --------------------------------------------------------------------------------

	@Test
	void publicaUnProcesamientoPropioEnListaYDevuelveLaPublicacionConLaImagenFirmada() {
		when(repositorio.publicar(any(), any(), anyString(), anyBoolean()))
				.thenReturn(Mono.just(new ResultadoPublicar(false, A)));
		when(repositorio.buscar(A, YO)).thenReturn(Mono.just(fila(A, YO, false, instante(0))));

		StepVerifier.create(servicio.publicar(YO, crear(PROCESAMIENTO.toString(), "  [prueba] hola  ", null)))
				.assertNext(p -> {
					assertThat(p.id()).isEqualTo(A.toString());
					assertThat(p.autor().id()).isEqualTo(YO.toString());
					assertThat(p.imagenClave()).isEqualTo("resultados/" + YO + "/" + A + ".jpg");
					assertThat(p.imagenUrl()).isEqualTo("https://firma/resultados/" + YO + "/" + A + ".jpg");
					assertThat(p.creada()).isEqualTo(Instant.parse("2026-11-28T15:00:00Z"));
					assertThat(p.meGusta()).isEqualTo(3);
					assertThat(p.meGustaMio()).isTrue();
					assertThat(p.comentarios()).isEqualTo(2);
				})
				.verifyComplete();
		// El texto se recorta, la privacidad por defecto es pública y el autor sale del token.
		verify(repositorio).publicar(PROCESAMIENTO, YO, "[prueba] hola", false);
	}

	@Test
	void sinTextoPublicaConTextoVacioYRespetaLaPrivacidad() {
		when(repositorio.publicar(any(), any(), anyString(), anyBoolean()))
				.thenReturn(Mono.just(new ResultadoPublicar(false, A)));
		when(repositorio.buscar(A, YO)).thenReturn(Mono.just(fila(A, YO, true, instante(0))));

		StepVerifier.create(servicio.publicar(YO, crear(PROCESAMIENTO.toString(), null, true)))
				.assertNext(p -> assertThat(p.privada()).isTrue())
				.verifyComplete();
		verify(repositorio).publicar(PROCESAMIENTO, YO, "", true);
	}

	@Test
	void unTextoDe500CaracteresSePublica() {
		when(repositorio.publicar(any(), any(), anyString(), anyBoolean()))
				.thenReturn(Mono.just(new ResultadoPublicar(false, A)));
		when(repositorio.buscar(A, YO)).thenReturn(Mono.just(fila(A, YO, false, instante(0))));

		StepVerifier.create(servicio.publicar(YO, crear(PROCESAMIENTO.toString(), "a".repeat(500), false)))
				.expectNextCount(1)
				.verifyComplete();
	}

	@Test
	void unTextoDeMasDe500CaracteresEs422SinConsultar() {
		StepVerifier.create(servicio.publicar(YO, crear(PROCESAMIENTO.toString(), "a".repeat(501), false)))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "texto"))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void loCuentaEnCaracteresUnicodeYNoEnUnidadesUtf16() {
		// 500 caracteres fuera del plano básico ocupan 1000 unidades UTF-16 y son válidos.
		when(repositorio.publicar(any(), any(), anyString(), anyBoolean()))
				.thenReturn(Mono.just(new ResultadoPublicar(false, A)));
		when(repositorio.buscar(A, YO)).thenReturn(Mono.just(fila(A, YO, false, instante(0))));

		StepVerifier.create(servicio.publicar(YO, crear(PROCESAMIENTO.toString(), "😀".repeat(500), false)))
				.expectNextCount(1)
				.verifyComplete();
	}

	@ParameterizedTest
	@ValueSource(strings = { "", "   ", "no-es-un-uuid", "33333333-3333-4333-8333" })
	void unProcesamientoQueNoEsUnUuidEs422SobreElCampo(String procesamiento) {
		StepVerifier.create(servicio.publicar(YO, crear(procesamiento, "x", false)))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido",
						"procesamientoId"))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void sinProcesamientoEs422SobreElCampo() {
		StepVerifier.create(servicio.publicar(YO, crear(null, "x", false)))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido",
						"procesamientoId"))
				.verify();
	}

	@Test
	void unProcesamientoAjenoOInexistenteEs404() {
		when(repositorio.publicar(any(), any(), anyString(), anyBoolean())).thenReturn(Mono.empty());

		StepVerifier.create(servicio.publicar(YO, crear(PROCESAMIENTO.toString(), "x", false)))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verify(repositorio, never()).buscar(any(), any());
	}

	@Test
	void unProcesamientoQueNoEstaEnListaEs409NoListo() {
		when(repositorio.publicar(any(), any(), anyString(), anyBoolean()))
				.thenReturn(Mono.just(new ResultadoPublicar(false, null)));

		StepVerifier.create(servicio.publicar(YO, crear(PROCESAMIENTO.toString(), "x", false)))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.CONFLICT, "procesamiento_no_listo", null))
				.verify();
	}

	@Test
	void unProcesamientoYaPublicadoEs409YaPublicado() {
		when(repositorio.publicar(any(), any(), anyString(), anyBoolean()))
				.thenReturn(Mono.just(new ResultadoPublicar(true, null)));

		StepVerifier.create(servicio.publicar(YO, crear(PROCESAMIENTO.toString(), "x", false)))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.CONFLICT, "ya_publicado", null))
				.verify();
	}

	@Test
	void unaCarreraConOtraPublicacionDelMismoProcesamientoEs409YaPublicado() {
		when(repositorio.publicar(any(), any(), anyString(), anyBoolean()))
				.thenReturn(Mono.error(new DuplicateKeyException("publicaciones_procesamiento_id_key")));

		StepVerifier.create(servicio.publicar(YO, crear(PROCESAMIENTO.toString(), "x", false)))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.CONFLICT, "ya_publicado", null))
				.verify();
	}

	@Test
	void siStorageFallaAlFirmarLaPublicacionResponde502() {
		when(repositorio.publicar(any(), any(), anyString(), anyBoolean()))
				.thenReturn(Mono.just(new ResultadoPublicar(false, A)));
		when(repositorio.buscar(A, YO)).thenReturn(Mono.just(fila(A, YO, false, instante(0))));
		when(storage.firmarUrl(anyString(), anyString())).thenReturn(Mono.error(new ErrorApi(HttpStatus.BAD_GATEWAY,
				"storage_no_disponible", "Storage no responde")));

		StepVerifier.create(servicio.publicar(YO, crear(PROCESAMIENTO.toString(), "x", false)))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.BAD_GATEWAY, "storage_no_disponible", null))
				.verify();
	}

	// Inicio ----------------------------------------------------------------------------------

	@Test
	void inicioDevuelveLaPaginaConElCursorDelUltimoEntregadoYPideUnaFilaMas() {
		when(repositorio.inicio(eq(YO), isNull(), anyInt())).thenReturn(Flux.just(
				fila(C, OTRO, false, instante(30)), fila(B, OTRO, false, instante(20)),
				fila(A, OTRO, false, instante(10))));

		StepVerifier.create(servicio.inicio(YO, "2", null))
				.assertNext(pagina -> {
					assertThat(pagina.elementos()).extracting("id").containsExactly(C.toString(), B.toString());
					assertThat(pagina.hayMas()).isTrue();
					assertThat(Cursor.decodificar(pagina.siguienteCursor())).isEqualTo(new Cursor(instante(20), B));
				})
				.verifyComplete();
		verify(repositorio).inicio(YO, null, 3);
	}

	@Test
	void inicioSinLimiteUsaDiezYUnaListaVaciaNoTieneCursor() {
		when(repositorio.inicio(eq(YO), any(), anyInt())).thenReturn(Flux.empty());

		StepVerifier.create(servicio.inicio(YO, null, null))
				.assertNext(pagina -> {
					assertThat(pagina.elementos()).isEmpty();
					assertThat(pagina.hayMas()).isFalse();
					assertThat(pagina.siguienteCursor()).isNull();
				})
				.verifyComplete();
		verify(repositorio).inicio(YO, null, PublicacionesService.LIMITE_INICIO + 1);
	}

	@Test
	void inicioConCursorPideLaPosicionDecodificada() {
		Cursor cursor = new Cursor(instante(20), B);
		when(repositorio.inicio(eq(YO), any(), anyInt())).thenReturn(Flux.just(fila(A, OTRO, false, instante(10))));

		StepVerifier.create(servicio.inicio(YO, "1", cursor.codificar()))
				.assertNext(pagina -> assertThat(pagina.elementos()).extracting("id").containsExactly(A.toString()))
				.verifyComplete();
		verify(repositorio).inicio(YO, cursor, 2);
	}

	@ParameterizedTest
	@ValueSource(strings = { "0", "51", "-1", "abc" })
	void inicioConLimiteInvalidoEs422SinConsultar(String limite) {
		StepVerifier.create(servicio.inicio(YO, limite, null))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "limite"))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void inicioConCursorInvalidoEs422SinConsultar() {
		StepVerifier.create(servicio.inicio(YO, null, "esto-no-es-un-cursor"))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "cursor"))
				.verify();
		verifyNoInteractions(repositorio);
	}

	// Publicaciones de un usuario ------------------------------------------------------------

	@Test
	void lasPublicacionesDeUnUsuarioUsanElLimiteDe18PorDefectoYElActorDelToken() {
		when(repositorio.deUsuario(eq(OTRO), eq(YO), any(), anyInt()))
				.thenReturn(Flux.just(fila(A, OTRO, false, instante(10))));

		StepVerifier.create(servicio.deUsuario(YO, OTRO.toString(), null, null))
				.assertNext(pagina -> assertThat(pagina.elementos()).hasSize(1))
				.verifyComplete();
		verify(repositorio).deUsuario(OTRO, YO, null, PublicacionesService.LIMITE_DE_USUARIO + 1);
	}

	@Test
	void unUsuarioInexistenteEs404() {
		when(repositorio.deUsuario(any(), any(), any(), anyInt())).thenReturn(Flux.empty());
		when(repositorio.existePerfil(OTRO)).thenReturn(Mono.just(false));

		StepVerifier.create(servicio.deUsuario(YO, OTRO.toString(), null, null))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
	}

	@Test
	void unUsuarioSinPublicacionesDevuelveUnaListaVacia() {
		when(repositorio.deUsuario(any(), any(), any(), anyInt())).thenReturn(Flux.empty());
		when(repositorio.existePerfil(OTRO)).thenReturn(Mono.just(true));

		StepVerifier.create(servicio.deUsuario(YO, OTRO.toString(), null, null))
				.assertNext(pagina -> {
					assertThat(pagina.elementos()).isEmpty();
					assertThat(pagina.hayMas()).isFalse();
				})
				.verifyComplete();
	}

	@Test
	void elPropioUsuarioSinPublicacionesNoConsultaSiExiste() {
		when(repositorio.deUsuario(any(), any(), any(), anyInt())).thenReturn(Flux.empty());

		StepVerifier.create(servicio.deUsuario(YO, YO.toString(), "5", null))
				.assertNext(pagina -> assertThat(pagina.elementos()).isEmpty())
				.verifyComplete();
		verify(repositorio, never()).existePerfil(any());
	}

	@Test
	void unIdDeUsuarioQueNoEsUuidEs404SinConsultar() {
		StepVerifier.create(servicio.deUsuario(YO, "no-es-uuid", null, null))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void lasPublicacionesDeUnUsuarioConLimiteInvalidoEs422() {
		StepVerifier.create(servicio.deUsuario(YO, OTRO.toString(), "0", null))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "limite"))
				.verify();
	}

	// Detalle ---------------------------------------------------------------------------------

	@Test
	void elDetalleDevuelveLaPublicacionVisible() {
		when(repositorio.buscar(A, YO)).thenReturn(Mono.just(fila(A, OTRO, false, instante(0))));

		StepVerifier.create(servicio.detalle(YO, A.toString()))
				.assertNext(p -> assertThat(p.id()).isEqualTo(A.toString()))
				.verifyComplete();
	}

	@Test
	void elDetalleDeUnaPrivadaAjenaOInexistenteEs404() {
		when(repositorio.buscar(A, YO)).thenReturn(Mono.empty());

		StepVerifier.create(servicio.detalle(YO, A.toString()))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
	}

	@Test
	void elDetalleDeUnIdQueNoEsUuidEs404SinConsultar() {
		StepVerifier.create(servicio.detalle(YO, "abc"))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verifyNoInteractions(repositorio);
	}

	// Publicaciones nuevas en tiempo real --------------------------------------------------------

	@Test
	void unaPublicacionPublicaEmiteUnaVezConSuIdYSuAutor() {
		when(repositorio.publicar(any(), any(), anyString(), anyBoolean()))
				.thenReturn(Mono.just(new ResultadoPublicar(false, A)));
		when(repositorio.buscar(A, YO)).thenReturn(Mono.just(fila(A, YO, false, instante(0))));

		StepVerifier.create(servicio.publicar(YO, crear(PROCESAMIENTO.toString(), "[prueba] hola", false)))
				.expectNextCount(1)
				.verifyComplete();
		verify(emisor).emitir(new EventoSocial.PublicacionCreada(A, YO, false));
		verifyNoMoreInteractions(emisor);
	}

	@Test
	void unaPublicacionPrivadaNoEmiteNada() {
		when(repositorio.publicar(any(), any(), anyString(), anyBoolean()))
				.thenReturn(Mono.just(new ResultadoPublicar(false, A)));
		when(repositorio.buscar(A, YO)).thenReturn(Mono.just(fila(A, YO, true, instante(0))));

		StepVerifier.create(servicio.publicar(YO, crear(PROCESAMIENTO.toString(), "[prueba] hola", true)))
				.expectNextCount(1)
				.verifyComplete();
		verifyNoInteractions(emisor);
	}

	@Test
	void sinIndicarLaPrivacidadSeEmiteComoPublica() {
		when(repositorio.publicar(any(), any(), anyString(), anyBoolean()))
				.thenReturn(Mono.just(new ResultadoPublicar(false, A)));
		when(repositorio.buscar(A, YO)).thenReturn(Mono.just(fila(A, YO, false, instante(0))));

		StepVerifier.create(servicio.publicar(YO, crear(PROCESAMIENTO.toString(), null, null)))
				.expectNextCount(1)
				.verifyComplete();
		verify(emisor).emitir(new EventoSocial.PublicacionCreada(A, YO, false));
	}

	@Test
	void unaPublicacionRechazadaNoEmiteNada() {
		when(repositorio.publicar(any(), any(), anyString(), anyBoolean()))
				.thenReturn(Mono.just(new ResultadoPublicar(true, null)));

		StepVerifier.create(servicio.publicar(YO, crear(PROCESAMIENTO.toString(), "x", false)))
				.expectError(ErrorApi.class)
				.verify();
		verifyNoInteractions(emisor);
	}

	@Test
	void siElEmisorFallaLaPublicacionSigueSiendoCorrecta() {
		when(repositorio.publicar(any(), any(), anyString(), anyBoolean()))
				.thenReturn(Mono.just(new ResultadoPublicar(false, A)));
		when(repositorio.buscar(A, YO)).thenReturn(Mono.just(fila(A, YO, false, instante(0))));
		doThrow(new IllegalStateException("sin flujo")).when(emisor).emitir(any());

		StepVerifier.create(servicio.publicar(YO, crear(PROCESAMIENTO.toString(), "x", false)))
				.assertNext(p -> assertThat(p.id()).isEqualTo(A.toString()))
				.verifyComplete();
	}

	@Test
	void editarYEliminarNoEmitenNada() {
		when(repositorio.actualizar(any(), any(), any(), any())).thenReturn(Mono.just(1L));
		when(repositorio.buscar(A, YO)).thenReturn(Mono.just(fila(A, YO, false, instante(0))));
		when(repositorio.eliminar(A, YO)).thenReturn(Mono.just(
				new PublicacionEliminada("resultados/" + YO + "/" + A + ".jpg", true)));

		StepVerifier.create(servicio.actualizar(YO, A.toString(), new ActualizarPublicacionPeticion("nuevo", false)))
				.expectNextCount(1)
				.verifyComplete();
		StepVerifier.create(servicio.eliminar(YO, A.toString())).verifyComplete();
		verifyNoInteractions(emisor);
	}

	// Actualizar ------------------------------------------------------------------------------

	@Test
	void actualizaElTextoYLaPrivacidadDeLaPropiaPublicacion() {
		when(repositorio.actualizar(any(), any(), any(), any())).thenReturn(Mono.just(1L));
		when(repositorio.buscar(A, YO)).thenReturn(Mono.just(fila(A, YO, true, instante(0))));

		StepVerifier.create(servicio.actualizar(YO, A.toString(), new ActualizarPublicacionPeticion(" nuevo ", true)))
				.assertNext(p -> assertThat(p.privada()).isTrue())
				.verifyComplete();
		verify(repositorio).actualizar(A, YO, "nuevo", true);
	}

	@Test
	void conSoloLaPrivacidadElTextoNoSeToca() {
		when(repositorio.actualizar(any(), any(), any(), any())).thenReturn(Mono.just(1L));
		when(repositorio.buscar(A, YO)).thenReturn(Mono.just(fila(A, YO, true, instante(0))));

		StepVerifier.create(servicio.actualizar(YO, A.toString(), new ActualizarPublicacionPeticion(null, true)))
				.expectNextCount(1)
				.verifyComplete();
		verify(repositorio).actualizar(A, YO, null, true);
	}

	@Test
	void unTextoVacioBorraElTexto() {
		when(repositorio.actualizar(any(), any(), any(), any())).thenReturn(Mono.just(1L));
		when(repositorio.buscar(A, YO)).thenReturn(Mono.just(fila(A, YO, false, instante(0))));

		StepVerifier.create(servicio.actualizar(YO, A.toString(), new ActualizarPublicacionPeticion("   ", null)))
				.expectNextCount(1)
				.verifyComplete();
		verify(repositorio).actualizar(A, YO, "", null);
	}

	@Test
	void sinCamposEs422SinCampoYSinConsultar() {
		StepVerifier.create(servicio.actualizar(YO, A.toString(), new ActualizarPublicacionPeticion(null, null)))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", null))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void unTextoDeMasDe500CaracteresAlActualizarEs422() {
		StepVerifier.create(servicio.actualizar(YO, A.toString(), new ActualizarPublicacionPeticion("a".repeat(501), null)))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "texto"))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void actualizarUnaPublicaAjenaEs403() {
		when(repositorio.actualizar(any(), any(), any(), any())).thenReturn(Mono.just(0L));
		when(repositorio.existeVisible(A, YO)).thenReturn(Mono.just(true));

		StepVerifier.create(servicio.actualizar(YO, A.toString(), new ActualizarPublicacionPeticion("x", null)))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.FORBIDDEN, "prohibido", null))
				.verify();
	}

	@Test
	void actualizarUnaPrivadaAjenaOInexistenteEs404() {
		when(repositorio.actualizar(any(), any(), any(), any())).thenReturn(Mono.just(0L));
		when(repositorio.existeVisible(A, YO)).thenReturn(Mono.just(false));

		StepVerifier.create(servicio.actualizar(YO, A.toString(), new ActualizarPublicacionPeticion("x", null)))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
	}

	@Test
	void actualizarConUnIdQueNoEsUuidEs404() {
		StepVerifier.create(servicio.actualizar(YO, "abc", new ActualizarPublicacionPeticion("x", null)))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verifyNoInteractions(repositorio);
	}

	// Eliminar --------------------------------------------------------------------------------

	@Test
	void eliminarConElProcesamientoExistenteConservaElArchivo() {
		when(repositorio.eliminar(A, YO)).thenReturn(Mono.just(
				new PublicacionEliminada("resultados/" + YO + "/" + A + ".jpg", true)));

		StepVerifier.create(servicio.eliminar(YO, A.toString())).verifyComplete();
		verify(storage, never()).eliminar(anyString(), any());
	}

	@Test
	void eliminarSinProcesamientoDeOrigenEliminaElArchivoDelResultado() {
		when(repositorio.eliminar(A, YO)).thenReturn(Mono.just(
				new PublicacionEliminada("resultados/" + YO + "/" + A + ".jpg", false)));

		StepVerifier.create(servicio.eliminar(YO, A.toString())).verifyComplete();
		verify(storage).eliminar("resultados", List.of(YO + "/" + A + ".jpg"));
	}

	@Test
	void siStorageFallaAlEliminarElArchivoLaRespuestaSigueSiendoCorrecta() {
		when(repositorio.eliminar(A, YO)).thenReturn(Mono.just(
				new PublicacionEliminada("resultados/" + YO + "/" + A + ".jpg", false)));
		when(storage.eliminar(anyString(), any())).thenReturn(Mono.error(new ErrorApi(HttpStatus.BAD_GATEWAY,
				"storage_no_disponible", "Storage no responde")));

		StepVerifier.create(servicio.eliminar(YO, A.toString())).verifyComplete();
	}

	@Test
	void nuncaEliminaUnArchivoFueraDeLaCarpetaDelAutor() {
		when(repositorio.eliminar(A, YO)).thenReturn(Mono.just(
				new PublicacionEliminada("resultados/" + OTRO + "/" + A + ".jpg", false)));

		StepVerifier.create(servicio.eliminar(YO, A.toString())).verifyComplete();
		verify(storage, never()).eliminar(anyString(), any());
	}

	@Test
	void eliminarUnaPublicaAjenaEs403SinTocarStorage() {
		when(repositorio.eliminar(A, YO)).thenReturn(Mono.empty());
		when(repositorio.existeVisible(A, YO)).thenReturn(Mono.just(true));

		StepVerifier.create(servicio.eliminar(YO, A.toString()))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.FORBIDDEN, "prohibido", null))
				.verify();
		verify(storage, never()).eliminar(anyString(), any());
	}

	@Test
	void eliminarUnaPrivadaAjenaOInexistenteEs404() {
		when(repositorio.eliminar(A, YO)).thenReturn(Mono.empty());
		when(repositorio.existeVisible(A, YO)).thenReturn(Mono.just(false));

		StepVerifier.create(servicio.eliminar(YO, A.toString()))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
	}

	@Test
	void eliminarConUnIdQueNoEsUuidEs404SinConsultar() {
		StepVerifier.create(servicio.eliminar(YO, "abc"))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verifyNoInteractions(repositorio);
	}
}
