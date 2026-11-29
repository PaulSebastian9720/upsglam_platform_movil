package ups.psn.jcr.procesamientos;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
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
import org.springframework.http.HttpStatus;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;
import reactor.core.publisher.Sinks;
import reactor.test.StepVerifier;
import tools.jackson.databind.json.JsonMapper;
import ups.psn.jcr.comun.Cursor;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.integracion.ClienteStorage;

/** Servicio del historial con dobles del repositorio y de Storage; no usa red ni base de datos. */
class HistorialServiceTest {

	private static final UUID YO = UUID.fromString("11111111-1111-4111-8111-111111111111");
	private static final UUID A = UUID.fromString("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa");
	private static final UUID B = UUID.fromString("bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb");
	private static final UUID C = UUID.fromString("cccccccc-cccc-4ccc-8ccc-cccccccccccc");

	private ProcesamientosRepository repositorio;
	private ClienteStorage storage;
	private HistorialService servicio;

	@BeforeEach
	void preparar() {
		repositorio = mock(ProcesamientosRepository.class);
		storage = mock(ClienteStorage.class);
		servicio = new HistorialService(repositorio, storage, JsonMapper.builder().build());

		when(storage.firmarUrl(eq("originales"), anyString())).thenAnswer(
				llamada -> Mono.just("https://firma/" + llamada.getArgument(1)));
		when(storage.firmarUrl(eq("resultados"), anyString())).thenAnswer(
				llamada -> Mono.just("https://firma/" + llamada.getArgument(1)));
		when(storage.eliminar(anyString(), any())).thenReturn(Mono.empty());
	}

	private static FilaProcesamiento lista(UUID id, Instant creado) {
		return new FilaProcesamiento(id, "media", "{\"nivel\":\"medio\"}", "lista",
				"originales/" + YO + "/" + id + ".webp", "resultados/" + YO + "/" + id + ".jpg", null, creado, null);
	}

	private static FilaProcesamiento fallo(UUID id, Instant creado) {
		return new FilaProcesamiento(id, "sobel", "{\"direccion\":\"ambas\"}", "fallo",
				"originales/" + YO + "/" + id + ".png", null, "imagen_muy_pequena", creado, null);
	}

	private static Instant instante(int segundos) {
		return Instant.parse("2026-11-28T15:00:00.123456Z").plusSeconds(segundos);
	}

	// Historial -----------------------------------------------------------------------------

	@Test
	void devuelveLaPaginaConElCursorDelUltimoElementoEntregadoYHayMas() {
		when(repositorio.listar(eq(YO), isNull(), anyInt())).thenReturn(Flux.just(
				lista(C, instante(30)), lista(B, instante(20)), lista(A, instante(10))));

		StepVerifier.create(servicio.historial(YO, "2", null))
				.assertNext(pagina -> {
					assertThat(pagina.elementos()).extracting("id").containsExactly(C.toString(), B.toString());
					assertThat(pagina.hayMas()).isTrue();
					Cursor cursor = Cursor.decodificar(pagina.siguienteCursor());
					assertThat(cursor).isEqualTo(new Cursor(instante(20), B));
				})
				.verifyComplete();
		// Pide una fila más que el límite para saber si quedan más.
		verify(repositorio).listar(YO, null, 3);
	}

	@Test
	void laUltimaPaginaNoTieneCursorNiHayMas() {
		when(repositorio.listar(eq(YO), any(), anyInt())).thenReturn(Flux.just(lista(B, instante(20)), lista(A, instante(10))));

		StepVerifier.create(servicio.historial(YO, "5", null))
				.assertNext(pagina -> {
					assertThat(pagina.elementos()).hasSize(2);
					assertThat(pagina.hayMas()).isFalse();
					assertThat(pagina.siguienteCursor()).isNull();
				})
				.verifyComplete();
	}

	@Test
	void sinLimiteUsaQuinceYSinHistorialDevuelveUnaListaVacia() {
		when(repositorio.listar(eq(YO), any(), anyInt())).thenReturn(Flux.empty());

		StepVerifier.create(servicio.historial(YO, null, null))
				.assertNext(pagina -> {
					assertThat(pagina.elementos()).isEmpty();
					assertThat(pagina.hayMas()).isFalse();
					assertThat(pagina.siguienteCursor()).isNull();
				})
				.verifyComplete();
		verify(repositorio).listar(YO, null, HistorialService.LIMITE_POR_DEFECTO + 1);
	}

	@Test
	void conCursorPideLaPosicionDecodificada() {
		Cursor cursor = new Cursor(instante(20), B);
		when(repositorio.listar(eq(YO), any(), anyInt())).thenReturn(Flux.just(lista(A, instante(10))));

		StepVerifier.create(servicio.historial(YO, "1", cursor.codificar()))
				.assertNext(pagina -> assertThat(pagina.elementos()).extracting("id").containsExactly(A.toString()))
				.verifyComplete();
		ArgumentCaptor<Cursor> captura = ArgumentCaptor.forClass(Cursor.class);
		verify(repositorio).listar(eq(YO), captura.capture(), eq(2));
		assertThat(captura.getValue()).isEqualTo(cursor);
	}

	@ParameterizedTest
	@ValueSource(strings = { "0", "51", "-1", "abc", "1.5" })
	void unLimiteFueraDeRangoEs422SinConsultar(String limite) {
		StepVerifier.create(servicio.historial(YO, limite, null))
				.expectErrorSatisfies(error -> assertThat(error).isInstanceOfSatisfying(ErrorApi.class, e -> {
					assertThat(e.estado()).isEqualTo(HttpStatus.UNPROCESSABLE_CONTENT);
					assertThat(e.codigo()).isEqualTo("campo_invalido");
					assertThat(e.campo()).isEqualTo("limite");
				}))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void unCursorInvalidoEs422SinConsultar() {
		StepVerifier.create(servicio.historial(YO, "5", "no-es-un-cursor"))
				.expectErrorSatisfies(error -> assertThat(error).isInstanceOfSatisfying(ErrorApi.class, e -> {
					assertThat(e.estado()).isEqualTo(HttpStatus.UNPROCESSABLE_CONTENT);
					assertThat(e.codigo()).isEqualTo("campo_invalido");
					assertThat(e.campo()).isEqualTo("cursor");
				}))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void unProcesamientoEnListaIncluyeLasDosUrlFirmadasYNingunError() {
		when(repositorio.listar(eq(YO), any(), anyInt())).thenReturn(Flux.just(lista(A, instante(10))));

		StepVerifier.create(servicio.historial(YO, null, null))
				.assertNext(pagina -> {
					var elemento = pagina.elementos().get(0);
					assertThat(elemento.estado()).isEqualTo("lista");
					assertThat(elemento.originalUrl()).isEqualTo("https://firma/" + YO + "/" + A + ".webp");
					assertThat(elemento.resultadoUrl()).isEqualTo("https://firma/" + YO + "/" + A + ".jpg");
					assertThat(elemento.resultadoClave()).isEqualTo("resultados/" + YO + "/" + A + ".jpg");
					assertThat(elemento.error()).isNull();
					assertThat(elemento.parametros()).containsEntry("nivel", "medio");
					// Con precisión de segundos.
					assertThat(elemento.creado()).isEqualTo(Instant.parse("2026-11-28T15:00:10Z"));
				})
				.verifyComplete();
	}

	@Test
	void unProcesamientoEnFalloIncluyeElErrorYNoTieneResultado() {
		when(repositorio.listar(eq(YO), any(), anyInt())).thenReturn(Flux.just(fallo(A, instante(10))));

		StepVerifier.create(servicio.historial(YO, null, null))
				.assertNext(pagina -> {
					var elemento = pagina.elementos().get(0);
					assertThat(elemento.estado()).isEqualTo("fallo");
					assertThat(elemento.error()).isEqualTo("imagen_muy_pequena");
					assertThat(elemento.resultadoUrl()).isNull();
					assertThat(elemento.resultadoClave()).isNull();
					assertThat(elemento.originalUrl()).isEqualTo("https://firma/" + YO + "/" + A + ".png");
				})
				.verifyComplete();
		verify(storage, never()).firmarUrl(eq("resultados"), anyString());
	}

	@Test
	void unFalloCuyoOriginalNoSePuedeFirmarNoHaceFallarLaLista() {
		when(storage.firmarUrl(eq("originales"), anyString())).thenReturn(Mono.error(
				new ErrorApi(HttpStatus.BAD_GATEWAY, "storage_no_disponible", "Storage rechazó la operación")));
		when(repositorio.listar(eq(YO), any(), anyInt())).thenReturn(Flux.just(fallo(A, instante(10))));

		StepVerifier.create(servicio.historial(YO, null, null))
				.assertNext(pagina -> {
					assertThat(pagina.elementos()).hasSize(1);
					assertThat(pagina.elementos().get(0).originalUrl()).isNull();
					assertThat(pagina.elementos().get(0).error()).isEqualTo("imagen_muy_pequena");
				})
				.verifyComplete();
	}

	@Test
	void siStorageFallaAlFirmarUnProcesamientoEnListaResponde502() {
		when(storage.firmarUrl(eq("resultados"), anyString())).thenReturn(Mono.error(
				new ErrorApi(HttpStatus.BAD_GATEWAY, "storage_no_disponible", "Storage no está disponible")));
		when(repositorio.listar(eq(YO), any(), anyInt())).thenReturn(Flux.just(lista(A, instante(10))));

		StepVerifier.create(servicio.historial(YO, null, null))
				.expectErrorSatisfies(error -> assertThat(error).isInstanceOfSatisfying(ErrorApi.class,
						e -> assertThat(e.codigo()).isEqualTo("storage_no_disponible")))
				.verify();
	}

	@Test
	void conservaElOrdenDeLaConsultaAunqueLasFirmasTerminenEnOtroOrden() {
		// La firma del primero tarda más que la de los demás.
		Sinks.One<String> lenta = Sinks.one();
		when(storage.firmarUrl("originales", YO + "/" + C + ".webp")).thenReturn(lenta.asMono());
		when(repositorio.listar(eq(YO), any(), anyInt())).thenReturn(Flux.just(
				fallo(C, instante(30)), lista(B, instante(20)), lista(A, instante(10))));
		var pagina = servicio.historial(YO, null, null);

		StepVerifier.create(pagina)
				.then(() -> lenta.tryEmitValue("https://firma/lenta"))
				.assertNext(resultado -> assertThat(resultado.elementos()).extracting("id")
						.containsExactly(C.toString(), B.toString(), A.toString()))
				.verifyComplete();
	}

	// Detalle -------------------------------------------------------------------------------

	@Test
	void elDetalleDevuelveElProcesamientoPropio() {
		when(repositorio.buscar(A, YO)).thenReturn(Mono.just(lista(A, instante(10))));

		StepVerifier.create(servicio.detalle(YO, A.toString()))
				.assertNext(respuesta -> {
					assertThat(respuesta.id()).isEqualTo(A.toString());
					assertThat(respuesta.estado()).isEqualTo("lista");
					assertThat(respuesta.resultadoUrl()).isNotNull();
				})
				.verifyComplete();
	}

	@Test
	void unDetalleAjenoOInexistenteEs404() {
		when(repositorio.buscar(A, YO)).thenReturn(Mono.empty());

		StepVerifier.create(servicio.detalle(YO, A.toString()))
				.expectErrorSatisfies(error -> esNoEncontrado(error))
				.verify();
		verifyNoInteractions(storage);
	}

	@Test
	void unIdentificadorQueNoEsUuidEs404SinConsultar() {
		StepVerifier.create(servicio.detalle(YO, "no-es-uuid"))
				.expectErrorSatisfies(error -> esNoEncontrado(error))
				.verify();
		verifyNoInteractions(repositorio);
	}

	// Métricas ------------------------------------------------------------------------------

	@Test
	void lasMetricasIncluyenLosKernelsEnOrden() {
		when(repositorio.buscarMetricas(A, YO)).thenReturn(Mono.just(new FilaMetricas(A, "0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f",
				"laplaciano", "lista", 1920, 1280, 4915200L, 4.46, 3.3, 3.2, 94.8, 410.2,
				"{\"decodificacion\":46.3,\"cola\":0.1,\"gpu\":37.2,\"codificacion\":11.0,\"total\":94.8}")));
		when(repositorio.kernels(A, YO)).thenReturn(Flux.just(
				new FilaKernel(1, "convolucion_gris", 16, 16, 120, 80, 2457600, 1.1),
				new FilaKernel(2, "convolucion_gris", 16, 16, 120, 80, 2457600, 3.36)));

		StepVerifier.create(servicio.metricas(YO, A.toString()))
				.assertNext(m -> {
					assertThat(m.procesamientoId()).isEqualTo(A.toString());
					assertThat(m.gpuSolicitudId()).isEqualTo("0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f");
					assertThat(m.hilosLanzados()).isEqualTo(4915200L);
					assertThat(m.msTotalApi()).isEqualTo(410.2);
					assertThat(m.tiemposServicio()).containsEntry("total", 94.8).containsKey("gpu");
					assertThat(m.kernels()).extracting("orden").containsExactly(1, 2);
					assertThat(m.kernels().get(0).bloque()).containsExactly(16, 16);
					assertThat(m.kernels().get(0).grid()).containsExactly(120, 80);
					assertThat(m.kernels().get(1).ms()).isEqualTo(3.36);
				})
				.verifyComplete();
	}

	@Test
	void unFalloDelServicioDeGpuExponeElIdDeLaSolicitudSinMetricas() {
		when(repositorio.buscarMetricas(A, YO)).thenReturn(Mono.just(new FilaMetricas(A,
				"b357f0f9a1c24d3e8f5a6b7c8d9e0f12", "media", "fallo", null, null, null, null, null, null, null,
				null, null)));
		when(repositorio.kernels(A, YO)).thenReturn(Flux.empty());

		StepVerifier.create(servicio.metricas(YO, A.toString()))
				.assertNext(m -> {
					assertThat(m.estado()).isEqualTo("fallo");
					assertThat(m.gpuSolicitudId()).isEqualTo("b357f0f9a1c24d3e8f5a6b7c8d9e0f12");
					assertThat(m.hilosLanzados()).isNull();
					assertThat(m.kernels()).isEmpty();
				})
				.verifyComplete();
	}

	@Test
	void unFalloPrevioALaGpuTieneLasMetricasNulasYLosKernelsVacios() {
		when(repositorio.buscarMetricas(A, YO)).thenReturn(Mono.just(new FilaMetricas(A, null, "media", "fallo", null,
				null, null, null, null, null, null, null, null)));
		when(repositorio.kernels(A, YO)).thenReturn(Flux.empty());

		StepVerifier.create(servicio.metricas(YO, A.toString()))
				.assertNext(m -> {
					assertThat(m.estado()).isEqualTo("fallo");
					assertThat(m.gpuSolicitudId()).isNull();
					assertThat(m.hilosLanzados()).isNull();
					assertThat(m.msKernel()).isNull();
					assertThat(m.msTotalApi()).isNull();
					assertThat(m.tiemposServicio()).isNull();
					assertThat(m.kernels()).isEmpty();
				})
				.verifyComplete();
	}

	@Test
	void lasMetricasDeUnProcesamientoAjenoSon404SinBuscarKernels() {
		when(repositorio.buscarMetricas(A, YO)).thenReturn(Mono.empty());

		StepVerifier.create(servicio.metricas(YO, A.toString()))
				.expectErrorSatisfies(error -> esNoEncontrado(error))
				.verify();
		verify(repositorio, never()).kernels(any(), any());
	}

	@Test
	void lasMetricasConUnIdentificadorInvalidoSon404() {
		StepVerifier.create(servicio.metricas(YO, "123"))
				.expectErrorSatisfies(error -> esNoEncontrado(error))
				.verify();
		verifyNoInteractions(repositorio);
	}

	// Eliminación ---------------------------------------------------------------------------

	@Test
	void eliminaElOriginalYElResultadoDeUnProcesamientoNoPublicado() {
		when(repositorio.eliminar(A, YO)).thenReturn(Mono.just(new ArchivosEliminados(
				"originales/" + YO + "/" + A + ".webp", "resultados/" + YO + "/" + A + ".jpg", false)));

		StepVerifier.create(servicio.eliminar(YO, A.toString())).verifyComplete();

		verify(storage).eliminar("originales", List.of(YO + "/" + A + ".webp"));
		verify(storage).eliminar("resultados", List.of(YO + "/" + A + ".jpg"));
	}

	@Test
	void siEstaPublicadoConservaElResultado() {
		when(repositorio.eliminar(A, YO)).thenReturn(Mono.just(new ArchivosEliminados(
				"originales/" + YO + "/" + A + ".webp", "resultados/" + YO + "/" + A + ".jpg", true)));

		StepVerifier.create(servicio.eliminar(YO, A.toString())).verifyComplete();

		verify(storage).eliminar("originales", List.of(YO + "/" + A + ".webp"));
		verify(storage, never()).eliminar(eq("resultados"), any());
	}

	@Test
	void unFalloSoloTieneOriginalQueEliminar() {
		when(repositorio.eliminar(A, YO)).thenReturn(Mono.just(new ArchivosEliminados(
				"originales/" + YO + "/" + A + ".png", null, false)));

		StepVerifier.create(servicio.eliminar(YO, A.toString())).verifyComplete();

		verify(storage).eliminar("originales", List.of(YO + "/" + A + ".png"));
		verify(storage, never()).eliminar(eq("resultados"), any());
	}

	@Test
	void siOtraFilaUsaElOriginalSoloEliminaElResultado() {
		when(repositorio.eliminar(A, YO)).thenReturn(Mono.just(new ArchivosEliminados(
				"originales/" + YO + "/" + B + ".webp", "resultados/" + YO + "/" + A + ".jpg", false, false, true)));

		StepVerifier.create(servicio.eliminar(YO, A.toString())).verifyComplete();

		verify(storage, never()).eliminar(eq("originales"), any());
		verify(storage).eliminar("resultados", List.of(YO + "/" + A + ".jpg"));
	}

	@Test
	void siOtraFilaUsaElOriginalYEstaPublicadoNoSeEliminaNingunArchivo() {
		when(repositorio.eliminar(A, YO)).thenReturn(Mono.just(new ArchivosEliminados(
				"originales/" + YO + "/" + B + ".webp", "resultados/" + YO + "/" + A + ".jpg", true, false, true)));

		StepVerifier.create(servicio.eliminar(YO, A.toString())).verifyComplete();

		verify(storage, never()).eliminar(anyString(), any());
	}

	@Test
	void laUltimaFilaQueUsaElOriginalLoEliminaConSuResultado() {
		when(repositorio.eliminar(A, YO)).thenReturn(Mono.just(new ArchivosEliminados(
				"originales/" + YO + "/" + B + ".webp", "resultados/" + YO + "/" + A + ".jpg", false, false, false)));

		StepVerifier.create(servicio.eliminar(YO, A.toString())).verifyComplete();

		verify(storage).eliminar("originales", List.of(YO + "/" + B + ".webp"));
		verify(storage).eliminar("resultados", List.of(YO + "/" + A + ".jpg"));
	}

	@Test
	void eliminarUnoAjenoOInexistenteEs404SinTocarStorage() {
		when(repositorio.eliminar(A, YO)).thenReturn(Mono.empty());

		StepVerifier.create(servicio.eliminar(YO, A.toString()))
				.expectErrorSatisfies(error -> esNoEncontrado(error))
				.verify();
		verifyNoInteractions(storage);
	}

	@Test
	void eliminarUnProcesamientoEnCursoEs409SinTocarStorage() {
		when(repositorio.eliminar(A, YO)).thenReturn(Mono.just(ArchivosEliminados.ocupado()));

		StepVerifier.create(servicio.eliminar(YO, A.toString()))
				.expectErrorSatisfies(error -> assertThat(error).isInstanceOfSatisfying(ErrorApi.class, e -> {
					assertThat(e.estado()).isEqualTo(HttpStatus.CONFLICT);
					assertThat(e.codigo()).isEqualTo("procesamiento_en_curso");
				}))
				.verify();
		verifyNoInteractions(storage);
	}

	@Test
	void eliminarConUnIdentificadorInvalidoEs404SinConsultar() {
		StepVerifier.create(servicio.eliminar(YO, "xyz"))
				.expectErrorSatisfies(error -> esNoEncontrado(error))
				.verify();
		verifyNoInteractions(repositorio);
		verifyNoInteractions(storage);
	}

	@Test
	void siStorageFallaLaFilaYaEliminadaNoCambiaLaRespuesta() {
		when(repositorio.eliminar(A, YO)).thenReturn(Mono.just(new ArchivosEliminados(
				"originales/" + YO + "/" + A + ".webp", "resultados/" + YO + "/" + A + ".jpg", false)));
		when(storage.eliminar(anyString(), any())).thenReturn(Mono.error(
				new ErrorApi(HttpStatus.BAD_GATEWAY, "storage_no_disponible", "Storage no está disponible")));

		StepVerifier.create(servicio.eliminar(YO, A.toString())).verifyComplete();

		// Intenta ambos archivos aunque el primero falle.
		verify(storage).eliminar("originales", List.of(YO + "/" + A + ".webp"));
		verify(storage).eliminar("resultados", List.of(YO + "/" + A + ".jpg"));
	}

	@Test
	void laEliminacionContinuaAunqueLaAplicacionCancele() {
		when(repositorio.eliminar(A, YO)).thenReturn(Mono.just(new ArchivosEliminados(
				"originales/" + YO + "/" + A + ".webp", "resultados/" + YO + "/" + A + ".jpg", false)));
		Sinks.Empty<Void> original = Sinks.empty();
		when(storage.eliminar(eq("originales"), any())).thenReturn(original.asMono());

		// La aplicación cierra la conexión mientras se elimina el original.
		StepVerifier.create(servicio.eliminar(YO, A.toString())).thenCancel().verify();
		verify(storage, never()).eliminar(eq("resultados"), any());

		original.tryEmitEmpty();

		verify(storage).eliminar("resultados", List.of(YO + "/" + A + ".jpg"));
	}

	private static void esNoEncontrado(Throwable error) {
		assertThat(error).isInstanceOfSatisfying(ErrorApi.class, e -> {
			assertThat(e.estado()).isEqualTo(HttpStatus.NOT_FOUND);
			assertThat(e.codigo()).isEqualTo("no_encontrado");
		});
	}
}
