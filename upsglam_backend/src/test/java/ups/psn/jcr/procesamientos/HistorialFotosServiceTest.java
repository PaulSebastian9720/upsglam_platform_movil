package ups.psn.jcr.procesamientos;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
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
import reactor.test.StepVerifier;
import tools.jackson.databind.json.JsonMapper;
import ups.psn.jcr.comun.Cursor;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.integracion.ClienteStorage;

/**
 * Historial agrupado por foto y ficha técnica de una foto, con dobles del repositorio y de Storage; no
 * usa red ni base de datos.
 */
class HistorialFotosServiceTest {

	private static final UUID YO = UUID.fromString("11111111-1111-4111-8111-111111111111");
	private static final UUID A = UUID.fromString("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa");
	private static final UUID B = UUID.fromString("bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb");
	private static final UUID C = UUID.fromString("cccccccc-cccc-4ccc-8ccc-cccccccccccc");
	private static final UUID D = UUID.fromString("dddddddd-dddd-4ddd-8ddd-dddddddddddd");
	private static final UUID PUBLICACION = UUID.fromString("eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee");

	/** Original de la primera foto, que comparten A, B y C; la segunda foto es la de D. */
	private static final String ORIGINAL_1 = "originales/" + YO + "/" + A + ".png";
	private static final String ORIGINAL_2 = "originales/" + YO + "/" + D + ".webp";

	private ProcesamientosRepository repositorio;
	private ClienteStorage storage;
	private HistorialService servicio;

	@BeforeEach
	void preparar() {
		repositorio = mock(ProcesamientosRepository.class);
		storage = mock(ClienteStorage.class);
		servicio = new HistorialService(repositorio, storage, JsonMapper.builder().build());
		when(storage.firmarUrl(anyString(), anyString())).thenAnswer(
				llamada -> Mono.just("https://firma/" + llamada.getArgument(0) + "/" + llamada.getArgument(1)));
	}

	private static Instant instante(int segundos) {
		return Instant.parse("2026-11-28T15:00:00.123456Z").plusSeconds(segundos);
	}

	private static FilaProcesamiento lista(UUID id, String original, String filtro, Instant creado, UUID publicacion) {
		return new FilaProcesamiento(id, filtro, "{\"nivel\":\"medio\"}", "lista", original,
				"resultados/" + YO + "/" + id + ".jpg", null, creado, publicacion);
	}

	private static FilaProcesamiento fallo(UUID id, String original, Instant creado) {
		return new FilaProcesamiento(id, "sobel", "{\"direccion\":\"ambas\"}", "fallo", original, null,
				"imagen_muy_pequena", creado, null);
	}

	/** Una foto de la lista, con su posición: el procesamiento más reciente del grupo. */
	private static List<FilaDeFoto> grupo(Instant posicion, UUID idPosicion, FilaProcesamiento... filas) {
		return java.util.Arrays.stream(filas).map(fila -> new FilaDeFoto(fila, posicion, idPosicion)).toList();
	}

	private static FilaMetricas metricas(UUID id, String filtro, String gpu) {
		return new FilaMetricas(id, gpu, filtro, "lista", 1920, 1280, 4915200L, 4.46, 3.3, 3.2, 94.8, 410.2,
				"{\"decodificacion\":46.3,\"cola\":0.1,\"gpu\":37.2,\"codificacion\":11.0,\"total\":94.8}");
	}

	private static FilaMetricas sinMetricas(UUID id, String filtro, String estado, String gpu) {
		return new FilaMetricas(id, gpu, filtro, estado, null, null, null, null, null, null, null, null, null);
	}

	private static FilaKernelDe kernel(UUID id, int orden, String nombre) {
		return new FilaKernelDe(id, new FilaKernel(orden, nombre, 16, 16, 120, 80, 2457600L, 1.1 * orden));
	}

	private static <T> List<T> unir(List<T> primera, List<T> segunda) {
		return java.util.stream.Stream.concat(primera.stream(), segunda.stream()).toList();
	}

	// GET /historial/fotos ------------------------------------------------------------------

	@Test
	void agrupaLosProcesamientosPorFotoEnElOrdenDelRepositorio() {
		var primera = grupo(instante(30), C, lista(C, ORIGINAL_1, "ups", instante(30), null),
				lista(B, ORIGINAL_1, "media", instante(20), null), lista(A, ORIGINAL_1, "sobel", instante(10), null));
		var segunda = grupo(instante(5), D, lista(D, ORIGINAL_2, "media", instante(5), null));
		when(repositorio.listarFotos(eq(YO), isNull(), anyInt())).thenReturn(Flux.fromIterable(unir(primera, segunda)));

		StepVerifier.create(servicio.fotos(YO, "5", null))
				.assertNext(pagina -> {
					assertThat(pagina.hayMas()).isFalse();
					assertThat(pagina.siguienteCursor()).isNull();
					assertThat(pagina.elementos()).hasSize(2);
					var foto1 = pagina.elementos().get(0);
					assertThat(foto1.originalClave()).isEqualTo(ORIGINAL_1);
					assertThat(foto1.procesamientos()).extracting("id")
							.containsExactly(C.toString(), B.toString(), A.toString());
					assertThat(foto1.procesamientos()).extracting("filtro").containsExactly("ups", "media", "sobel");
					assertThat(foto1.creado()).isEqualTo(Instant.parse("2026-11-28T15:00:30Z"));
					var foto2 = pagina.elementos().get(1);
					assertThat(foto2.originalClave()).isEqualTo(ORIGINAL_2);
					assertThat(foto2.procesamientos()).extracting("id").containsExactly(D.toString());
				})
				.verifyComplete();
	}

	@Test
	void elCursorEsLaPosicionDeLaUltimaFotoEntregadaYNuncaParteUnaFoto() {
		var primera = grupo(instante(30), C, lista(C, ORIGINAL_1, "ups", instante(30), null),
				lista(A, ORIGINAL_1, "sobel", instante(10), null));
		var segunda = grupo(instante(5), D, lista(D, ORIGINAL_2, "media", instante(5), null));
		when(repositorio.listarFotos(eq(YO), isNull(), anyInt())).thenReturn(Flux.fromIterable(unir(primera, segunda)));

		StepVerifier.create(servicio.fotos(YO, "1", null))
				.assertNext(pagina -> {
					// Una sola foto, completa, con sus dos procesamientos.
					assertThat(pagina.elementos()).hasSize(1);
					assertThat(pagina.elementos().get(0).procesamientos()).hasSize(2);
					assertThat(pagina.hayMas()).isTrue();
					// El cursor es la fecha y el id del procesamiento más reciente de esa foto.
					assertThat(Cursor.decodificar(pagina.siguienteCursor())).isEqualTo(new Cursor(instante(30), C));
				})
				.verifyComplete();
		// Pide una foto más que el límite para saber si quedan más.
		verify(repositorio).listarFotos(YO, null, 2);
		// La foto que no se entrega no se firma.
		verify(storage, never()).firmarUrl(eq("originales"), eq(rutaDe(ORIGINAL_2)));
	}

	@Test
	void conCursorPideLaPosicionDecodificada() {
		Cursor cursor = new Cursor(instante(30), C);
		when(repositorio.listarFotos(eq(YO), any(), anyInt())).thenReturn(
				Flux.fromIterable(grupo(instante(5), D, lista(D, ORIGINAL_2, "media", instante(5), null))));

		StepVerifier.create(servicio.fotos(YO, "1", cursor.codificar()))
				.assertNext(pagina -> assertThat(pagina.elementos()).hasSize(1))
				.verifyComplete();
		ArgumentCaptor<Cursor> captura = ArgumentCaptor.forClass(Cursor.class);
		verify(repositorio).listarFotos(eq(YO), captura.capture(), eq(2));
		assertThat(captura.getValue()).isEqualTo(cursor);
	}

	@Test
	void sinFotosDevuelveUnaListaVaciaYUsaElLimitePorDefecto() {
		when(repositorio.listarFotos(eq(YO), any(), anyInt())).thenReturn(Flux.empty());

		StepVerifier.create(servicio.fotos(YO, null, null))
				.assertNext(pagina -> {
					assertThat(pagina.elementos()).isEmpty();
					assertThat(pagina.hayMas()).isFalse();
					assertThat(pagina.siguienteCursor()).isNull();
				})
				.verifyComplete();
		verify(repositorio).listarFotos(YO, null, HistorialService.LIMITE_FOTOS_POR_DEFECTO + 1);
		verifyNoInteractions(storage);
	}

	@ParameterizedTest
	@ValueSource(strings = { "0", "51", "-1", "abc" })
	void unLimiteFueraDeRangoEs422SinConsultar(String limite) {
		StepVerifier.create(servicio.fotos(YO, limite, null))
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
		StepVerifier.create(servicio.fotos(YO, "5", "no-es-un-cursor"))
				.expectErrorSatisfies(error -> assertThat(error).isInstanceOfSatisfying(ErrorApi.class, e -> {
					assertThat(e.estado()).isEqualTo(HttpStatus.UNPROCESSABLE_CONTENT);
					assertThat(e.codigo()).isEqualTo("campo_invalido");
					assertThat(e.campo()).isEqualTo("cursor");
				}))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void elOriginalSeFirmaUnaVezPorFotoYCadaResultadoUnaVez() {
		when(repositorio.listarFotos(eq(YO), any(), anyInt())).thenReturn(Flux.fromIterable(grupo(instante(30), C,
				lista(C, ORIGINAL_1, "ups", instante(30), null), lista(B, ORIGINAL_1, "media", instante(20), null))));

		StepVerifier.create(servicio.fotos(YO, null, null))
				.assertNext(pagina -> {
					var foto = pagina.elementos().get(0);
					assertThat(foto.originalUrl()).isEqualTo("https://firma/originales/" + YO + "/" + A + ".png");
					assertThat(foto.procesamientos().get(0).resultadoUrl())
							.isEqualTo("https://firma/resultados/" + YO + "/" + C + ".jpg");
					assertThat(foto.procesamientos().get(0).resultadoClave())
							.isEqualTo("resultados/" + YO + "/" + C + ".jpg");
				})
				.verifyComplete();
		verify(storage, times(1)).firmarUrl(eq("originales"), anyString());
		verify(storage, times(2)).firmarUrl(eq("resultados"), anyString());
	}

	@Test
	void unaFotoConUnaPublicacionYOtraSinEllaIndicaSuPublicacionId() {
		when(repositorio.listarFotos(eq(YO), any(), anyInt())).thenReturn(Flux.fromIterable(grupo(instante(30), C,
				lista(C, ORIGINAL_1, "ups", instante(30), PUBLICACION), lista(B, ORIGINAL_1, "media", instante(20), null))));

		StepVerifier.create(servicio.fotos(YO, null, null))
				.assertNext(pagina -> assertThat(pagina.elementos().get(0).procesamientos())
						.extracting("publicacionId").containsExactly(PUBLICACION.toString(), null))
				.verifyComplete();
	}

	@Test
	void unProcesamientoEnFalloIncluyeElErrorYNoTieneResultado() {
		when(repositorio.listarFotos(eq(YO), any(), anyInt())).thenReturn(Flux.fromIterable(grupo(instante(30), C,
				fallo(C, ORIGINAL_1, instante(30)), lista(B, ORIGINAL_1, "media", instante(20), null))));

		StepVerifier.create(servicio.fotos(YO, null, null))
				.assertNext(pagina -> {
					var fallido = pagina.elementos().get(0).procesamientos().get(0);
					assertThat(fallido.estado()).isEqualTo("fallo");
					assertThat(fallido.error()).isEqualTo("imagen_muy_pequena");
					assertThat(fallido.resultadoUrl()).isNull();
					assertThat(fallido.resultadoClave()).isNull();
					// La lista no incluye la ficha técnica.
					assertThat(fallido.metricas()).isNull();
				})
				.verifyComplete();
		verify(storage, never()).firmarUrl(eq("resultados"), eq(rutaDe("resultados/" + YO + "/" + C + ".jpg")));
	}

	@Test
	void unaFotoSinNingunProcesamientoEnListaToleraQueSuOriginalNoSePuedaFirmar() {
		when(storage.firmarUrl(eq("originales"), anyString())).thenReturn(Mono.error(
				new ErrorApi(HttpStatus.BAD_GATEWAY, "storage_no_disponible", "Storage rechazó la operación")));
		when(repositorio.listarFotos(eq(YO), any(), anyInt())).thenReturn(
				Flux.fromIterable(grupo(instante(30), C, fallo(C, ORIGINAL_1, instante(30)))));

		StepVerifier.create(servicio.fotos(YO, null, null))
				.assertNext(pagina -> {
					assertThat(pagina.elementos().get(0).originalUrl()).isNull();
					assertThat(pagina.elementos().get(0).originalClave()).isEqualTo(ORIGINAL_1);
				})
				.verifyComplete();
	}

	@Test
	void unaFotoConUnProcesamientoEnListaNoTolera() {
		when(storage.firmarUrl(eq("originales"), anyString())).thenReturn(Mono.error(
				new ErrorApi(HttpStatus.BAD_GATEWAY, "storage_no_disponible", "Storage rechazó la operación")));
		when(repositorio.listarFotos(eq(YO), any(), anyInt())).thenReturn(
				Flux.fromIterable(grupo(instante(30), C, lista(C, ORIGINAL_1, "media", instante(30), null))));

		StepVerifier.create(servicio.fotos(YO, null, null))
				.expectErrorSatisfies(error -> assertThat(error).isInstanceOfSatisfying(ErrorApi.class,
						e -> assertThat(e.codigo()).isEqualTo("storage_no_disponible")))
				.verify();
	}

	// GET /procesamientos/{id}/foto ---------------------------------------------------------

	@Test
	void laFotoDevuelveTodosSusProcesamientosConLaFichaTecnicaYLosKernelsDeCada() {
		var ups = lista(C, ORIGINAL_1, "ups", instante(30), PUBLICACION);
		var media = lista(B, ORIGINAL_1, "media", instante(20), null);
		var pequena = fallo(A, ORIGINAL_1, instante(10));
		when(repositorio.fichasDeFoto(B, YO)).thenReturn(Flux.just(
				new FilaFicha(ups, metricas(C, "ups", "gpu-c")),
				new FilaFicha(media, metricas(B, "media", "gpu-b")),
				new FilaFicha(pequena, sinMetricas(A, "sobel", "fallo", "gpu-a"))));
		when(repositorio.kernelsDeFoto(B, YO)).thenReturn(Flux.just(kernel(B, 1, "convolucion_rgb"),
				kernel(C, 1, "sobel"), kernel(C, 2, "colorear_ups")));

		StepVerifier.create(servicio.foto(YO, B.toString()))
				.assertNext(foto -> {
					assertThat(foto.originalClave()).isEqualTo(ORIGINAL_1);
					assertThat(foto.originalUrl()).isEqualTo("https://firma/originales/" + YO + "/" + A + ".png");
					assertThat(foto.creado()).isEqualTo(Instant.parse("2026-11-28T15:00:30Z"));
					assertThat(foto.procesamientos()).extracting("id")
							.containsExactly(C.toString(), B.toString(), A.toString());

					var upsRespuesta = foto.procesamientos().get(0);
					assertThat(upsRespuesta.publicacionId()).isEqualTo(PUBLICACION.toString());
					var m = upsRespuesta.metricas();
					assertThat(m.gpuSolicitudId()).isEqualTo("gpu-c");
					assertThat(m.ancho()).isEqualTo(1920);
					assertThat(m.alto()).isEqualTo(1280);
					assertThat(m.hilosLanzados()).isEqualTo(4915200L);
					assertThat(m.msKernel()).isEqualTo(4.46);
					assertThat(m.msCpuGpu()).isEqualTo(3.3);
					assertThat(m.msGpuCpu()).isEqualTo(3.2);
					assertThat(m.msTotalServicio()).isEqualTo(94.8);
					assertThat(m.msTotalApi()).isEqualTo(410.2);
					assertThat(m.tiemposServicio()).containsKeys("decodificacion", "cola", "gpu", "codificacion", "total");
					assertThat(m.kernels()).extracting("kernel").containsExactly("sobel", "colorear_ups");
					assertThat(m.kernels()).extracting("orden").containsExactly(1, 2);
					assertThat(m.kernels().get(0).bloque()).containsExactly(16, 16);
					assertThat(m.kernels().get(0).grid()).containsExactly(120, 80);
					assertThat(m.kernels().get(0).hilos()).isEqualTo(2457600L);

					var mediaRespuesta = foto.procesamientos().get(1);
					assertThat(mediaRespuesta.publicacionId()).isNull();
					assertThat(mediaRespuesta.metricas().kernels()).extracting("kernel").containsExactly("convolucion_rgb");
				})
				.verifyComplete();
	}

	@Test
	void unProcesamientoQueFalloAntesDeLaGpuTieneLaFichaSinValoresYSinKernels() {
		var pequena = fallo(A, ORIGINAL_1, instante(10));
		when(repositorio.fichasDeFoto(A, YO)).thenReturn(Flux.just(new FilaFicha(pequena, sinMetricas(A, "sobel", "fallo", null))));
		when(repositorio.kernelsDeFoto(A, YO)).thenReturn(Flux.empty());

		StepVerifier.create(servicio.foto(YO, A.toString()))
				.assertNext(foto -> {
					var fallido = foto.procesamientos().get(0);
					assertThat(fallido.estado()).isEqualTo("fallo");
					assertThat(fallido.error()).isEqualTo("imagen_muy_pequena");
					var m = fallido.metricas();
					assertThat(m).isNotNull();
					assertThat(m.gpuSolicitudId()).isNull();
					assertThat(m.ancho()).isNull();
					assertThat(m.alto()).isNull();
					assertThat(m.hilosLanzados()).isNull();
					assertThat(m.msKernel()).isNull();
					assertThat(m.msCpuGpu()).isNull();
					assertThat(m.msGpuCpu()).isNull();
					assertThat(m.msTotalServicio()).isNull();
					assertThat(m.msTotalApi()).isNull();
					assertThat(m.tiemposServicio()).isNull();
					assertThat(m.kernels()).isEmpty();
					// El original se firma aunque ninguna fila de la foto esté en lista.
					assertThat(foto.originalUrl()).isNotNull();
				})
				.verifyComplete();
	}

	@Test
	void unFalloDelServicioDeGpuConservaSuIdentificadorSinMetricas() {
		var pequena = fallo(A, ORIGINAL_1, instante(10));
		when(repositorio.fichasDeFoto(A, YO)).thenReturn(Flux.just(
				new FilaFicha(pequena, sinMetricas(A, "sobel", "fallo", "0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f"))));
		when(repositorio.kernelsDeFoto(A, YO)).thenReturn(Flux.empty());

		StepVerifier.create(servicio.foto(YO, A.toString()))
				.assertNext(foto -> {
					var m = foto.procesamientos().get(0).metricas();
					assertThat(m.gpuSolicitudId()).isEqualTo("0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f");
					assertThat(m.hilosLanzados()).isNull();
					assertThat(m.kernels()).isEmpty();
				})
				.verifyComplete();
	}

	@Test
	void unProcesamientoAjenoOInexistenteEs404SinConsultarLosKernels() {
		when(repositorio.fichasDeFoto(A, YO)).thenReturn(Flux.empty());

		StepVerifier.create(servicio.foto(YO, A.toString()))
				.expectErrorSatisfies(error -> assertThat(error).isInstanceOfSatisfying(ErrorApi.class, e -> {
					assertThat(e.estado()).isEqualTo(HttpStatus.NOT_FOUND);
					assertThat(e.codigo()).isEqualTo("no_encontrado");
				}))
				.verify();
		verify(repositorio, never()).kernelsDeFoto(any(), any());
		verifyNoInteractions(storage);
	}

	@Test
	void unIdentificadorQueNoEsUuidEs404SinConsultar() {
		StepVerifier.create(servicio.foto(YO, "no-es-un-uuid"))
				.expectErrorSatisfies(error -> assertThat(error).isInstanceOfSatisfying(ErrorApi.class,
						e -> assertThat(e.estado()).isEqualTo(HttpStatus.NOT_FOUND)))
				.verify();
		verifyNoInteractions(repositorio);
	}

	// publicacionId en el historial y el detalle ----------------------------------------------

	@Test
	void elHistorialYElDetalleIndicanLaPublicacionONull() {
		var publicada = lista(C, ORIGINAL_1, "ups", instante(30), PUBLICACION);
		var sinPublicar = lista(B, ORIGINAL_1, "media", instante(20), null);
		when(repositorio.listar(eq(YO), any(), anyInt())).thenReturn(Flux.just(publicada, sinPublicar));
		when(repositorio.buscar(C, YO)).thenReturn(Mono.just(publicada));
		when(repositorio.buscar(B, YO)).thenReturn(Mono.just(sinPublicar));

		StepVerifier.create(servicio.historial(YO, null, null))
				.assertNext(pagina -> assertThat(pagina.elementos()).extracting("publicacionId")
						.containsExactly(PUBLICACION.toString(), null))
				.verifyComplete();
		StepVerifier.create(servicio.detalle(YO, C.toString()))
				.assertNext(p -> assertThat(p.publicacionId()).isEqualTo(PUBLICACION.toString()))
				.verifyComplete();
		StepVerifier.create(servicio.detalle(YO, B.toString()))
				.assertNext(p -> assertThat(p.publicacionId()).isNull())
				.verifyComplete();
	}

	private static String rutaDe(String clave) {
		return clave.substring(clave.indexOf('/') + 1);
	}
}
