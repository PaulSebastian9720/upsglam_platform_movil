package ups.psn.jcr.procesamientos;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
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
import java.util.Map;
import java.util.UUID;
import java.util.function.Predicate;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import reactor.core.publisher.Mono;
import reactor.core.publisher.Sinks;
import reactor.test.StepVerifier;
import tools.jackson.databind.json.JsonMapper;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.comun.FormatoImagen;
import ups.psn.jcr.integracion.ClienteGpu;
import ups.psn.jcr.integracion.ClienteStorage;
import ups.psn.jcr.integracion.ErrorGpu;
import ups.psn.jcr.integracion.RespuestaGpu;
import ups.psn.jcr.procesamientos.dto.ProcesamientoRespuesta;

/**
 * Procesamientos sobre el original de otro procesamiento ({@code originalDe}), con dobles del
 * repositorio, de Storage y de la GPU. La decisión entre reutilizar, rechazar o crear la toma el
 * repositorio en una transacción; aquí se comprueba lo que el servicio hace con cada resultado.
 */
class ProcesamientosSobreOriginalTest {

	private static final UUID YO = UUID.fromString("11111111-1111-4111-8111-111111111111");
	private static final UUID ORIGEN = UUID.fromString("22222222-2222-4222-8222-222222222222");
	private static final UUID EXISTENTE = UUID.fromString("33333333-3333-4333-8333-333333333333");
	private static final String CLAVE_ORIGINAL = "originales/" + YO + "/" + ORIGEN + ".png";
	private static final String GPU_ID = "0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f";
	private static final Instant CREADO = Instant.parse("2026-11-28T15:04:05.123456Z");

	private static final byte[] PNG = { (byte) 0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A, 1, 2 };
	private static final byte[] JPEG = { (byte) 0xFF, (byte) 0xD8, (byte) 0xFF, 1, 2, 3 };

	private ProcesamientosRepository repositorio;
	private ClienteStorage storage;
	private ClienteGpu gpu;
	private HistorialService historial;
	private ProcesamientosService servicio;

	@BeforeEach
	void preparar() {
		repositorio = mock(ProcesamientosRepository.class);
		storage = mock(ClienteStorage.class);
		gpu = mock(ClienteGpu.class);
		historial = mock(HistorialService.class);
		servicio = new ProcesamientosService(repositorio, storage, gpu, CatalogoDePrueba.validador(), historial,
				JsonMapper.builder().build());

		when(repositorio.registrarExito(any(), anyLong())).thenReturn(Mono.just(412.5));
		when(repositorio.marcarFallo(any(), any(), any(), anyString(), anyString())).thenReturn(Mono.just(1L));
		when(storage.descargar("originales", YO + "/" + ORIGEN + ".png")).thenReturn(Mono.just(PNG));
		when(storage.subir(anyString(), anyString(), any(), any())).thenReturn(Mono.empty());
		when(storage.eliminar(anyString(), any())).thenReturn(Mono.empty());
		when(storage.firmarUrl(eq("originales"), anyString())).thenReturn(Mono.just("https://firma/original"));
		when(storage.firmarUrl(eq("resultados"), anyString())).thenReturn(Mono.just("https://firma/resultado"));
		when(gpu.descargarResultado(GPU_ID)).thenReturn(Mono.just(JPEG));
	}

	private void reserva(ReservaOriginal reserva) {
		when(repositorio.reservarSobreOriginal(any(), any(), any(), anyString(), anyString(), any()))
				.thenReturn(Mono.just(reserva));
	}

	private void gpuResponde(String filtro, Map<String, Object> parametros) {
		RespuestaGpu.Kernel kernel = new RespuestaGpu.Kernel("convolucion_rgb", List.of(16, 16, 1), List.of(120, 80),
				2457600, 1.5);
		when(gpu.procesar(any(), any(), anyString(), any())).thenReturn(Mono.just(new RespuestaGpu(GPU_ID, "ok", filtro,
				parametros, 1920, 1280,
				new RespuestaGpu.Metricas(List.of(16, 16, 1), List.of(120, 80), 2457600, 1.5, 3.3, 3.2, List.of(kernel)),
				Map.of("decodificacion", 46.3, "cola", 0.1, "gpu", 37.2, "codificacion", 11.0, "total", 94.8),
				"/api/resultados/" + GPU_ID)));
	}

	private Mono<ResultadoProcesamiento> atender(byte[] imagen, Map<String, String> campos) {
		return servicio.atender(YO, imagen, campos, System.nanoTime());
	}

	private static Map<String, String> sobre(String filtro, String... parametros) {
		java.util.LinkedHashMap<String, String> campos = new java.util.LinkedHashMap<>();
		campos.put("filtro", filtro);
		campos.put("originalDe", ORIGEN.toString());
		for (int i = 0; i < parametros.length; i += 2) {
			campos.put(parametros[i], parametros[i + 1]);
		}
		return campos;
	}

	private static FilaProcesamiento fila(String estado, String filtro, String parametros) {
		return new FilaProcesamiento(EXISTENTE, filtro, parametros, estado, CLAVE_ORIGINAL,
				"lista".equals(estado) ? "resultados/" + YO + "/" + EXISTENTE + ".jpg" : null, null, CREADO, null);
	}

	private static void esApi(Throwable error, HttpStatus estado, String codigo) {
		assertThat(error).isInstanceOfSatisfying(ErrorApi.class, e -> {
			assertThat(e.estado()).isEqualTo(estado);
			assertThat(e.codigo()).isEqualTo(codigo);
		});
	}

	// Combinaciones de imagen y originalDe ---------------------------------------------------

	@Test
	void conImagenYOriginalDeResponde400SinTocarNada() {
		StepVerifier.create(atender(PNG, sobre("media")))
				.expectErrorSatisfies(e -> esApi(e, HttpStatus.BAD_REQUEST, "cuerpo_invalido"))
				.verify();
		verifyNoInteractions(repositorio, storage, gpu, historial);
	}

	@Test
	void sinImagenNiOriginalDeResponde400SinTocarNada() {
		StepVerifier.create(atender(null, Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> esApi(e, HttpStatus.BAD_REQUEST, "cuerpo_invalido"))
				.verify();
		verifyNoInteractions(repositorio, storage, gpu, historial);
	}

	@Test
	void unOriginalDeVacioResponde400SinTocarNada() {
		StepVerifier.create(atender(null, Map.of("filtro", "media", "originalDe", "  ")))
				.expectErrorSatisfies(e -> esApi(e, HttpStatus.BAD_REQUEST, "cuerpo_invalido"))
				.verify();
		verifyNoInteractions(repositorio, storage, gpu, historial);
	}

	@Test
	void conImagenYSinOriginalDeProcesaLaImagenYResponde201() {
		gpuResponde("media", Map.of("nivel", "medio"));
		when(repositorio.crear(any(), any(), anyString(), anyString(), anyString())).thenReturn(Mono.just(CREADO));

		StepVerifier.create(atender(PNG, Map.of("filtro", "media")))
				.assertNext(r -> {
					assertThat(r.reutilizado()).isFalse();
					assertThat(r.procesamiento().estado()).isEqualTo("lista");
				})
				.verifyComplete();
		verify(storage).subir(eq("originales"), anyString(), any(), eq(PNG));
		verify(repositorio, never()).reservarSobreOriginal(any(), any(), any(), anyString(), anyString(), any());
	}

	// Validación previa ------------------------------------------------------------------------

	@Test
	void unOriginalDeQueNoEsUuidEs404SinConsultar() {
		StepVerifier.create(atender(null, Map.of("filtro", "media", "originalDe", "no-es-un-id")))
				.expectErrorSatisfies(e -> esApi(e, HttpStatus.NOT_FOUND, "no_encontrado"))
				.verify();
		verifyNoInteractions(repositorio, storage, gpu);
	}

	@Test
	void unFiltroInvalidoEs422AntesDeBuscarElOriginal() {
		StepVerifier.create(atender(null, sobre("sepia")))
				.expectErrorSatisfies(e -> {
					esApi(e, HttpStatus.UNPROCESSABLE_CONTENT, "parametro_invalido");
					assertThat(((ErrorApi) e).campo()).isEqualTo("filtro");
				})
				.verify();
		verifyNoInteractions(repositorio, storage, gpu);
	}

	@Test
	void unParametroFueraDeRangoEs422SinConsultar() {
		StepVerifier.create(atender(null, sobre("laplaciano", "intensidad", "11")))
				.expectErrorSatisfies(e -> esApi(e, HttpStatus.UNPROCESSABLE_CONTENT, "parametro_invalido"))
				.verify();
		verifyNoInteractions(repositorio, storage, gpu);
	}

	@Test
	void sinFiltroEs400SinConsultar() {
		StepVerifier.create(atender(null, Map.of("originalDe", ORIGEN.toString())))
				.expectErrorSatisfies(e -> esApi(e, HttpStatus.BAD_REQUEST, "cuerpo_invalido"))
				.verify();
		verifyNoInteractions(repositorio, storage, gpu);
	}

	@Test
	void unOriginalAjenoInexistenteOQueNoEstaListoEs404SinTocarStorageNiGpu() {
		when(repositorio.reservarSobreOriginal(any(), any(), any(), anyString(), anyString(), any()))
				.thenReturn(Mono.empty());

		StepVerifier.create(atender(null, sobre("media")))
				.expectErrorSatisfies(e -> {
					esApi(e, HttpStatus.NOT_FOUND, "no_encontrado");
					assertThat(e).isNotInstanceOf(ErrorProcesamiento.class);
				})
				.verify();
		verifyNoInteractions(storage, gpu);
		verify(repositorio, never()).registrarExito(any(), anyLong());
	}

	// Repetición de un filtro ya aplicado ---------------------------------------------------

	@Test
	void unFiltroYaAplicadoDevuelveElExistenteSinGpuNiStorage() {
		FilaProcesamiento existente = fila("lista", "media", "{\"nivel\":\"medio\"}");
		reserva(new ReservaOriginal.Repetida(existente));
		ProcesamientoRespuesta respuesta = new ProcesamientoRespuesta(EXISTENTE.toString(), "media",
				Map.of("nivel", "medio"), "lista", "https://firma/original", CLAVE_ORIGINAL, "https://firma/resultado",
				"resultados/" + YO + "/" + EXISTENTE + ".jpg", Instant.parse("2026-11-28T15:04:05Z"));
		when(historial.aRespuesta(existente)).thenReturn(Mono.just(respuesta));

		StepVerifier.create(atender(null, sobre("media")))
				.assertNext(r -> {
					assertThat(r.reutilizado()).isTrue();
					assertThat(r.procesamiento()).isSameAs(respuesta);
				})
				.verifyComplete();
		verifyNoInteractions(gpu, storage);
		verify(repositorio, never()).crear(any(), any(), anyString(), anyString(), anyString());
		verify(repositorio, never()).registrarExito(any(), anyLong());
		verify(repositorio, never()).marcarFallo(any(), any(), any(), anyString(), anyString());
	}

	@Test
	void unaSolicitudIdenticaEnCursoEs409ConElIdDeLaQueSigueEnCurso() {
		reserva(new ReservaOriginal.EnCurso(EXISTENTE));

		StepVerifier.create(atender(null, sobre("media")))
				.expectErrorSatisfies(e -> {
					esApi(e, HttpStatus.CONFLICT, "procesamiento_en_curso");
					assertThat(e).isInstanceOfSatisfying(ErrorProcesamiento.class,
							ep -> assertThat(ep.procesamientoId()).isEqualTo(EXISTENTE.toString()));
				})
				.verify();
		verifyNoInteractions(gpu, storage, historial);
	}

	// Comparación de parámetros -----------------------------------------------------------------

	@SuppressWarnings("unchecked")
	private Predicate<FilaProcesamiento> predicado(Map<String, String> campos) {
		reserva(new ReservaOriginal.EnCurso(EXISTENTE));
		atender(null, campos).onErrorResume(e -> Mono.empty()).block();
		ArgumentCaptor<Predicate<FilaProcesamiento>> captura = ArgumentCaptor.forClass(Predicate.class);
		verify(repositorio).reservarSobreOriginal(any(), eq(YO), eq(ORIGEN), anyString(), anyString(), captura.capture());
		return captura.getValue();
	}

	@Test
	void omitirUnParametroEquivaleAPedirSuValorPorDefecto() {
		Predicate<FilaProcesamiento> mismos = predicado(sobre("media"));

		assertThat(mismos.test(fila("lista", "media", "{\"nivel\":\"medio\"}"))).isTrue();
		assertThat(mismos.test(fila("aplicando", "media", "{}"))).isTrue();
		assertThat(mismos.test(fila("lista", "media", "{\"nivel\":\"fuerte\"}"))).isFalse();
	}

	@Test
	void unNumeroSeComparaPorValorYNoPorSuEscritura() {
		Predicate<FilaProcesamiento> mismos = predicado(sobre("nitidez", "intensidad", "1.50"));

		assertThat(mismos.test(fila("lista", "nitidez", "{\"intensidad\":1.5}"))).isTrue();
		assertThat(mismos.test(fila("lista", "nitidez", "{\"intensidad\":1.50}"))).isTrue();
		assertThat(mismos.test(fila("lista", "nitidez", "{\"intensidad\":1.0}"))).isFalse();
		assertThat(mismos.test(fila("lista", "nitidez", "{\"intensidad\":1.6}"))).isFalse();
	}

	@Test
	void elValorPorDefectoNumericoCoincideConUnoEscritoConDecimales() {
		Predicate<FilaProcesamiento> mismos = predicado(sobre("nitidez", "intensidad", "1.0"));

		assertThat(mismos.test(fila("lista", "nitidez", "{\"intensidad\":1}"))).isTrue();
		assertThat(mismos.test(fila("lista", "nitidez", "{}"))).isTrue();
	}

	@Test
	void unFiltroSinParametrosCoincideSiempre() {
		Predicate<FilaProcesamiento> mismos = predicado(sobre("ups", "nivel", "fuerte"));

		assertThat(mismos.test(fila("lista", "ups", "{}"))).isTrue();
	}

	@Test
	void guardaLosParametrosPedidosAlRegistrarLaFila() {
		predicado(sobre("nitidez", "intensidad", "1.50"));

		ArgumentCaptor<String> pedidos = ArgumentCaptor.forClass(String.class);
		verify(repositorio).reservarSobreOriginal(any(), any(), any(), eq("nitidez"), pedidos.capture(), any());
		assertThat(pedidos.getValue()).isEqualTo("{\"intensidad\":1.5}");
	}

	// Procesamiento nuevo sobre el original compartido --------------------------------------------

	@Test
	void unFiltroNuevoDescargaElOriginalSinSubirloYGuardaSoloElResultado() {
		reserva(new ReservaOriginal.Nueva(CLAVE_ORIGINAL, CREADO));
		gpuResponde("cromatica", Map.of("variante", "vertical"));

		StepVerifier.create(atender(null, sobre("cromatica", "variante", "vertical")))
				.assertNext(r -> {
					assertThat(r.reutilizado()).isFalse();
					ProcesamientoRespuesta p = r.procesamiento();
					assertThat(p.estado()).isEqualTo("lista");
					assertThat(p.filtro()).isEqualTo("cromatica");
					assertThat(p.parametros()).containsEntry("variante", "vertical");
					assertThat(p.id()).isNotEqualTo(ORIGEN.toString());
					assertThat(p.originalClave()).isEqualTo(CLAVE_ORIGINAL);
					assertThat(p.resultadoClave()).isEqualTo("resultados/" + YO + "/" + p.id() + ".jpg");
					assertThat(p.originalUrl()).isEqualTo("https://firma/original");
					assertThat(p.resultadoUrl()).isEqualTo("https://firma/resultado");
				})
				.verifyComplete();

		verify(storage).descargar("originales", YO + "/" + ORIGEN + ".png");
		verify(storage, never()).subir(eq("originales"), anyString(), any(), any());
		verify(storage).subir(eq("resultados"), anyString(), eq(MediaType.IMAGE_JPEG), eq(JPEG));
		verify(storage).firmarUrl("originales", YO + "/" + ORIGEN + ".png");
		verify(gpu).procesar(eq(PNG), eq(FormatoImagen.PNG), eq("cromatica"), eq(Map.of("variante", "vertical")));
		verify(repositorio, never()).crear(any(), any(), anyString(), anyString(), anyString());
	}

	@Test
	void laFilaNuevaTieneElIdDeLaSolicitudYElOriginalDelOrigen() {
		reserva(new ReservaOriginal.Nueva(CLAVE_ORIGINAL, CREADO));
		gpuResponde("media", Map.of("nivel", "medio"));

		ProcesamientoRespuesta p = atender(null, sobre("media")).block().procesamiento();

		ArgumentCaptor<UUID> id = ArgumentCaptor.forClass(UUID.class);
		verify(repositorio).reservarSobreOriginal(id.capture(), eq(YO), eq(ORIGEN), eq("media"), anyString(), any());
		assertThat(id.getValue().toString()).isEqualTo(p.id());
		ArgumentCaptor<RegistroExito> exito = ArgumentCaptor.forClass(RegistroExito.class);
		verify(repositorio).registrarExito(exito.capture(), anyLong());
		assertThat(exito.getValue().id()).isEqualTo(id.getValue());
		assertThat(exito.getValue().resultadoClave()).isEqualTo(p.resultadoClave());
	}

	@Test
	void elFormatoSeDetectaEnElOriginalDescargado() {
		reserva(new ReservaOriginal.Nueva("originales/" + YO + "/" + ORIGEN + ".webp", CREADO));
		byte[] webp = { 'R', 'I', 'F', 'F', 1, 2, 3, 4, 'W', 'E', 'B', 'P', 9, 9 };
		when(storage.descargar("originales", YO + "/" + ORIGEN + ".webp")).thenReturn(Mono.just(webp));
		gpuResponde("media", Map.of("nivel", "medio"));

		atender(null, sobre("media")).block();

		verify(gpu).procesar(eq(webp), eq(FormatoImagen.WEBP), eq("media"), any());
	}

	@Test
	void siNoSePuedeDescargarElOriginalLaFilaQuedaEnFalloYElOriginalNoSeToca() {
		reserva(new ReservaOriginal.Nueva(CLAVE_ORIGINAL, CREADO));
		when(storage.descargar(anyString(), anyString())).thenReturn(Mono.error(new ErrorApi(HttpStatus.BAD_GATEWAY,
				"storage_no_disponible", "Storage no está disponible")));

		StepVerifier.create(atender(null, sobre("media")))
				.expectErrorSatisfies(e -> {
					esApi(e, HttpStatus.BAD_GATEWAY, "storage_no_disponible");
					assertThat(e).isInstanceOfSatisfying(ErrorProcesamiento.class,
							ep -> verify(repositorio).marcarFallo(UUID.fromString(ep.procesamientoId()), YO, null,
									"storage_no_disponible", "Storage no está disponible"));
				})
				.verify();
		verifyNoInteractions(gpu);
		verify(storage, never()).eliminar(anyString(), any());
		verify(repositorio, never()).registrarExito(any(), anyLong());
	}

	@Test
	void unOriginalQueYaNoEsUnaImagenDejaLaFilaEnFallo() {
		reserva(new ReservaOriginal.Nueva(CLAVE_ORIGINAL, CREADO));
		when(storage.descargar(anyString(), anyString())).thenReturn(Mono.just("texto".getBytes()));

		StepVerifier.create(atender(null, sobre("media")))
				.expectErrorSatisfies(e -> esApi(e, HttpStatus.BAD_GATEWAY, "error_procesamiento"))
				.verify();
		verifyNoInteractions(gpu);
		verify(storage, never()).eliminar(anyString(), any());
	}

	@Test
	void siLaGpuFallaLaFilaQuedaEnFalloYElOriginalCompartidoSeConserva() {
		reserva(new ReservaOriginal.Nueva(CLAVE_ORIGINAL, CREADO));
		when(gpu.procesar(any(), any(), anyString(), any())).thenReturn(Mono.error(new ErrorGpu(
				HttpStatus.UNPROCESSABLE_CONTENT, "imagen_muy_pequena", "La imagen es demasiado pequeña",
				"imagen_muy_pequena", "El lado menor mide 32 px", GPU_ID)));

		StepVerifier.create(atender(null, sobre("media")))
				.expectErrorSatisfies(e -> {
					esApi(e, HttpStatus.UNPROCESSABLE_CONTENT, "imagen_muy_pequena");
					assertThat(e).isInstanceOfSatisfying(ErrorProcesamiento.class,
							ep -> verify(repositorio).marcarFallo(eq(UUID.fromString(ep.procesamientoId())), eq(YO),
									eq(GPU_ID), eq("imagen_muy_pequena"), anyString()));
				})
				.verify();
		verify(storage, never()).eliminar(anyString(), any());
		verify(storage, never()).subir(anyString(), anyString(), any(), any());
	}

	// Cancelación ---------------------------------------------------------------------------------

	@Test
	void siSeCancelaMientrasSeReservaLaFilaCreadaSeCierraComoCancelada() {
		Sinks.One<ReservaOriginal> reserva = Sinks.one();
		when(repositorio.reservarSobreOriginal(any(), any(), any(), anyString(), anyString(), any()))
				.thenReturn(reserva.asMono());

		StepVerifier.create(atender(null, sobre("media"))).expectSubscription().thenCancel().verify();

		// La reserva sigue en vuelo: todavía no hay fila que cerrar.
		verify(repositorio, never()).marcarFallo(any(), any(), any(), anyString(), anyString());

		reserva.tryEmitValue(new ReservaOriginal.Nueva(CLAVE_ORIGINAL, CREADO));

		verify(repositorio).marcarFallo(any(), eq(YO), isNull(), eq("solicitud_cancelada"), anyString());
		verifyNoInteractions(gpu);
		verify(storage, never()).descargar(anyString(), anyString());
	}
}
