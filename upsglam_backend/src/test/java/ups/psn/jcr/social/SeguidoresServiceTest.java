package ups.psn.jcr.social;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;
import reactor.test.StepVerifier;
import ups.psn.jcr.comun.Cursor;
import ups.psn.jcr.comun.ErrorApi;

/** Servicio de seguidores con un doble del repositorio; no usa red ni base de datos. */
class SeguidoresServiceTest {

	private static final UUID YO = UUID.fromString("11111111-1111-4111-8111-111111111111");
	private static final UUID OTRO = UUID.fromString("22222222-2222-4222-8222-222222222222");
	private static final UUID A = UUID.fromString("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa");
	private static final UUID B = UUID.fromString("bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb");
	private static final UUID C = UUID.fromString("cccccccc-cccc-4ccc-8ccc-cccccccccccc");

	private SeguidoresRepository repositorio;
	private SeguidoresService servicio;

	@BeforeEach
	void preparar() {
		repositorio = mock(SeguidoresRepository.class);
		servicio = new SeguidoresService(repositorio);
	}

	private static FilaPerfilSocial perfil(UUID id, long seguidores, boolean loSigo) {
		return new FilaPerfilSocial(id, "usuario_" + id.toString().substring(0, 4), "Nombre " + id, "descripción",
				null, 2, 5, seguidores, loSigo);
	}

	private static FilaSeguimiento fila(UUID id, int segundos) {
		return new FilaSeguimiento(perfil(id, 1, true),
				Instant.parse("2026-11-28T15:00:00.123456Z").minusSeconds(segundos));
	}

	private static void esperaError(Throwable error, HttpStatus estado, String codigo, String campo) {
		assertThat(error).isInstanceOfSatisfying(ErrorApi.class, e -> {
			assertThat(e.estado()).isEqualTo(estado);
			assertThat(e.codigo()).isEqualTo(codigo);
			assertThat(e.campo()).isEqualTo(campo);
		});
	}

	// Seguir y dejar de seguir -------------------------------------------------------------------

	@Test
	void seguirDevuelveElPerfilSeguidoSinCorreoYConLoSigo() {
		when(repositorio.seguir(OTRO, YO)).thenReturn(Mono.just(perfil(OTRO, 4, true)));

		StepVerifier.create(servicio.seguir(YO, OTRO.toString()))
				.assertNext(p -> {
					assertThat(p.id()).isEqualTo(OTRO.toString());
					assertThat(p.correo()).isNull();
					assertThat(p.seguidores()).isEqualTo(4);
					assertThat(p.loSigo()).isTrue();
					assertThat(p.publicaciones()).isEqualTo(2);
					assertThat(p.meGusta()).isEqualTo(5);
				})
				.verifyComplete();
	}

	@Test
	void dejarDeSeguirDevuelveElPerfilConLoSigoFalso() {
		when(repositorio.dejarDeSeguir(OTRO, YO)).thenReturn(Mono.just(perfil(OTRO, 3, false)));

		StepVerifier.create(servicio.dejarDeSeguir(YO, OTRO.toString()))
				.assertNext(p -> {
					assertThat(p.seguidores()).isEqualTo(3);
					assertThat(p.loSigo()).isFalse();
					assertThat(p.correo()).isNull();
				})
				.verifyComplete();
	}

	@Test
	void seguirOSeguirseAUnoMismoResponde422ConElCampoIdSinConsultarLaBase() {
		StepVerifier.create(servicio.seguir(YO, YO.toString()))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "id"))
				.verify();
		StepVerifier.create(servicio.dejarDeSeguir(YO, YO.toString().toUpperCase()))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "id"))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void seguirUnUsuarioInexistenteResponde404() {
		when(repositorio.seguir(OTRO, YO)).thenReturn(Mono.empty());
		when(repositorio.dejarDeSeguir(OTRO, YO)).thenReturn(Mono.empty());

		StepVerifier.create(servicio.seguir(YO, OTRO.toString()))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		StepVerifier.create(servicio.dejarDeSeguir(YO, OTRO.toString()))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
	}

	@Test
	void unIdentificadorQueNoEsUnUuidSeTrataComoInexistente() {
		StepVerifier.create(servicio.seguir(YO, "no-es-uuid"))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		StepVerifier.create(servicio.dejarDeSeguir(YO, "123"))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void siElUsuarioSeEliminaDuranteLaOperacionResponde404() {
		when(repositorio.seguir(OTRO, YO)).thenReturn(Mono.error(new DataIntegrityViolationException("fk")));

		StepVerifier.create(servicio.seguir(YO, OTRO.toString()))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
	}

	// Seguidores ---------------------------------------------------------------------------------

	@Test
	void seguidoresDeOtraCuentaResponde403SinConsultarLaBase() {
		StepVerifier.create(servicio.seguidores(YO, OTRO.toString(), null, null))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.FORBIDDEN, "prohibido", null))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void seguidoresConUnIdQueNoEsUuidResponde404() {
		StepVerifier.create(servicio.seguidores(YO, "abc", null, null))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
	}

	@Test
	void seguidoresPropiosUsaElLimiteDe20PorDefectoYPideUnaFilaMas() {
		when(repositorio.seguidores(eq(YO), isNull(), anyInt())).thenReturn(Flux.just(fila(A, 0)));

		StepVerifier.create(servicio.seguidores(YO, YO.toString(), null, null))
				.assertNext(p -> {
					assertThat(p.elementos()).hasSize(1);
					assertThat(p.elementos().get(0).correo()).isNull();
					assertThat(p.hayMas()).isFalse();
					assertThat(p.siguienteCursor()).isNull();
				})
				.verifyComplete();
		verify(repositorio).seguidores(YO, null, 21);
	}

	@Test
	void seguidoresPaginaConCursorConLaFechaYElIdDelUltimoEntregado() {
		FilaSeguimiento a = fila(A, 0);
		FilaSeguimiento b = fila(B, 1);
		FilaSeguimiento c = fila(C, 2);
		when(repositorio.seguidores(eq(YO), isNull(), anyInt())).thenReturn(Flux.just(a, b, c));

		StepVerifier.create(servicio.seguidores(YO, YO.toString(), "2", null))
				.assertNext(p -> {
					assertThat(p.elementos()).extracting(e -> e.id()).containsExactly(A.toString(), B.toString());
					assertThat(p.hayMas()).isTrue();
					assertThat(Cursor.decodificar(p.siguienteCursor())).isEqualTo(new Cursor(b.creado(), B));
				})
				.verifyComplete();
		verify(repositorio).seguidores(YO, null, 3);
	}

	@Test
	void seguidoresEnviaElCursorDecodificadoAlRepositorio() {
		Cursor cursor = new Cursor(Instant.parse("2026-11-28T14:59:58Z"), B);
		when(repositorio.seguidores(any(), any(), anyInt())).thenReturn(Flux.empty());

		StepVerifier.create(servicio.seguidores(YO, YO.toString(), "5", cursor.codificar()))
				.assertNext(p -> assertThat(p.elementos()).isEmpty())
				.verifyComplete();
		ArgumentCaptor<Cursor> captura = ArgumentCaptor.forClass(Cursor.class);
		verify(repositorio).seguidores(eq(YO), captura.capture(), eq(6));
		assertThat(captura.getValue()).isEqualTo(cursor);
	}

	@Test
	void seguidoresConLimiteOCursorInvalidosResponde422() {
		StepVerifier.create(servicio.seguidores(YO, YO.toString(), "0", null))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "limite"))
				.verify();
		StepVerifier.create(servicio.seguidores(YO, YO.toString(), "51", null))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "limite"))
				.verify();
		StepVerifier.create(servicio.seguidores(YO, YO.toString(), null, "basura"))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "cursor"))
				.verify();
		verifyNoInteractions(repositorio);
	}

	// Seguidos -----------------------------------------------------------------------------------

	@Test
	void seguidosListaLosPerfilesConLoSigo() {
		when(repositorio.seguidos(eq(YO), isNull(), anyInt())).thenReturn(Flux.just(fila(A, 0), fila(B, 1)));

		StepVerifier.create(servicio.seguidos(YO, null, null))
				.assertNext(p -> {
					assertThat(p.elementos()).hasSize(2);
					assertThat(p.elementos()).allSatisfy(e -> {
						assertThat(e.loSigo()).isTrue();
						assertThat(e.correo()).isNull();
					});
					assertThat(p.hayMas()).isFalse();
				})
				.verifyComplete();
		verify(repositorio).seguidos(YO, null, 21);
	}

	@Test
	void seguidosPaginaYValidaLosParametros() {
		FilaSeguimiento a = fila(A, 0);
		when(repositorio.seguidos(eq(YO), isNull(), anyInt())).thenReturn(Flux.just(a, fila(B, 1)));

		StepVerifier.create(servicio.seguidos(YO, "1", null))
				.assertNext(p -> {
					assertThat(p.elementos()).extracting(e -> e.id()).containsExactly(A.toString());
					assertThat(p.hayMas()).isTrue();
					assertThat(Cursor.decodificar(p.siguienteCursor())).isEqualTo(new Cursor(a.creado(), A));
				})
				.verifyComplete();
		StepVerifier.create(servicio.seguidos(YO, "x", null))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "limite"))
				.verify();
		StepVerifier.create(servicio.seguidos(YO, null, "basura"))
				.expectErrorSatisfies(e -> esperaError(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "cursor"))
				.verify();
	}

	@Test
	void unaListaSinFilasDevuelveUnaPaginaVacia() {
		when(repositorio.seguidos(any(), any(), anyInt())).thenReturn(Flux.empty());

		StepVerifier.create(servicio.seguidos(YO, null, null))
				.assertNext(p -> {
					assertThat(p.elementos()).isEqualTo(List.of());
					assertThat(p.hayMas()).isFalse();
					assertThat(p.siguienteCursor()).isNull();
				})
				.verifyComplete();
	}
}
