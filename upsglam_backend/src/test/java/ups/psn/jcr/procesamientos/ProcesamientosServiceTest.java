package ups.psn.jcr.procesamientos;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyDouble;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.inOrder;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicBoolean;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.mockito.InOrder;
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

/** Servicio con dobles del repositorio, de Storage y del cliente de GPU; no usa red ni base de datos. */
class ProcesamientosServiceTest {

	private static final UUID YO = UUID.fromString("11111111-1111-4111-8111-111111111111");
	private static final String GPU_ID = "0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f";
	private static final Instant CREADO = Instant.parse("2026-11-28T15:04:05.123456Z");

	private static final byte[] WEBP = { 'R', 'I', 'F', 'F', 1, 2, 3, 4, 'W', 'E', 'B', 'P', 9, 9 };
	private static final byte[] JPEG = { (byte) 0xFF, (byte) 0xD8, (byte) 0xFF, 1, 2, 3 };
	private static final byte[] PNG = { (byte) 0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A, 1, 2 };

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

		when(repositorio.crear(any(), any(), anyString(), anyString(), anyString())).thenReturn(Mono.just(CREADO));
		when(repositorio.registrarExito(any(), anyLong())).thenReturn(Mono.just(412.5));
		when(repositorio.marcarFallo(any(), any(), any(), anyString(), anyString())).thenReturn(Mono.just(1L));
		when(storage.subir(anyString(), anyString(), any(), any())).thenReturn(Mono.empty());
		when(storage.eliminar(anyString(), any())).thenReturn(Mono.empty());
		when(storage.firmarUrl(eq("originales"), anyString())).thenReturn(Mono.just("https://firma/original"));
		when(storage.firmarUrl(eq("resultados"), anyString())).thenReturn(Mono.just("https://firma/resultado"));
		when(gpu.descargarResultado(GPU_ID)).thenReturn(Mono.just(JPEG));
	}

	private static RespuestaGpu.Kernel kernel(String nombre, long hilos, double ms) {
		return new RespuestaGpu.Kernel(nombre, List.of(16, 16, 1), List.of(120, 80), hilos, ms);
	}

	private static RespuestaGpu respuesta(String filtro, Map<String, Object> parametros,
			List<RespuestaGpu.Kernel> kernels) {
		long hilos = kernels.stream().mapToLong(RespuestaGpu.Kernel::hilos).sum();
		double ms = kernels.stream().mapToDouble(RespuestaGpu.Kernel::ms).sum();
		return new RespuestaGpu(GPU_ID, "ok", filtro, parametros, 1920, 1280,
				new RespuestaGpu.Metricas(List.of(16, 16, 1), List.of(120, 80), hilos, ms, 3.3, 3.2, kernels),
				Map.of("decodificacion", 46.3, "cola", 0.1, "gpu", 37.2, "codificacion", 11.0, "total", 94.8),
				"/api/resultados/" + GPU_ID);
	}

	private static RespuestaGpu respuestaMedia() {
		return respuesta("media", Map.of("nivel", "medio"), List.of(kernel("convolucion_rgb", 2457600, 1.5)));
	}

	private void gpuResponde(RespuestaGpu respuesta) {
		when(gpu.procesar(any(), any(), anyString(), any())).thenReturn(Mono.just(respuesta));
	}

	private Mono<?> procesar(byte[] imagen, Map<String, String> campos) {
		return servicio.procesar(YO, imagen, campos, System.nanoTime());
	}

	private static ErrorProcesamiento esErrorProcesamiento(Throwable error, HttpStatus estado, String codigo) {
		assertThat(error).isInstanceOf(ErrorProcesamiento.class);
		ErrorProcesamiento e = (ErrorProcesamiento) error;
		assertThat(e.estado()).isEqualTo(estado);
		assertThat(e.codigo()).isEqualTo(codigo);
		assertThat(e.procesamientoId()).isNotBlank();
		assertThat(e.adicionales()).containsEntry("procesamientoId", e.procesamientoId());
		return e;
	}

	private void ningunaFilaDeExito() {
		verify(repositorio, never()).registrarExito(any(), anyLong());
	}

	// Éxito ------------------------------------------------------------------------------------

	@Test
	void unaImagenValidaTerminaEnListaConLasUrlFirmadasYLosParametrosAplicados() {
		gpuResponde(respuestaMedia());

		StepVerifier.create(servicio.procesar(YO, WEBP, Map.of("filtro", "media"), System.nanoTime()))
				.assertNext(r -> {
					assertThat(r.estado()).isEqualTo("lista");
					assertThat(r.filtro()).isEqualTo("media");
					assertThat(r.parametros()).containsEntry("nivel", "medio");
					assertThat(r.originalUrl()).isEqualTo("https://firma/original");
					assertThat(r.resultadoUrl()).isEqualTo("https://firma/resultado");
					assertThat(r.originalClave()).isEqualTo("originales/" + YO + "/" + r.id() + ".webp");
					assertThat(r.resultadoClave()).isEqualTo("resultados/" + YO + "/" + r.id() + ".jpg");
					assertThat(r.creado()).isEqualTo(Instant.parse("2026-11-28T15:04:05Z"));
				})
				.verifyComplete();

		verify(repositorio, never()).marcarFallo(any(), any(), any(), anyString(), anyString());
	}

	@Test
	void ejecutaLosPasosEnElOrdenDelFlujo() {
		gpuResponde(respuestaMedia());

		servicio.procesar(YO, WEBP, Map.of("filtro", "media", "nivel", "fuerte"), System.nanoTime()).block();

		InOrder orden = inOrder(repositorio, storage, gpu);
		orden.verify(repositorio).crear(any(), eq(YO), eq("media"), anyString(), anyString());
		orden.verify(storage).subir(eq("originales"), anyString(), eq(FormatoImagen.WEBP.tipo()), eq(WEBP));
		orden.verify(gpu).procesar(eq(WEBP), eq(FormatoImagen.WEBP), eq("media"), eq(Map.of("nivel", "fuerte")));
		orden.verify(gpu).descargarResultado(GPU_ID);
		orden.verify(storage).subir(eq("resultados"), anyString(), eq(MediaType.IMAGE_JPEG), eq(JPEG));
		orden.verify(repositorio).registrarExito(any(), anyLong());
	}

	@Test
	void usaLasMismasClavesParaLaFilaElOriginalYElResultado() {
		gpuResponde(respuestaMedia());

		var r = servicio.procesar(YO, PNG, Map.of("filtro", "media"), System.nanoTime()).block();

		ArgumentCaptor<String> claveOriginal = ArgumentCaptor.forClass(String.class);
		verify(repositorio).crear(eq(UUID.fromString(r.id())), eq(YO), eq("media"), anyString(), claveOriginal.capture());
		assertThat(claveOriginal.getValue()).isEqualTo("originales/" + YO + "/" + r.id() + ".png");
		verify(storage).subir("originales", YO + "/" + r.id() + ".png", FormatoImagen.PNG.tipo(), PNG);
		verify(storage).subir("resultados", YO + "/" + r.id() + ".jpg", MediaType.IMAGE_JPEG, JPEG);
		verify(storage).firmarUrl("originales", YO + "/" + r.id() + ".png");
		verify(storage).firmarUrl("resultados", YO + "/" + r.id() + ".jpg");
	}

	@Test
	void guardaLosParametrosPedidosAlRegistrarYLosAplicadosAlTerminar() {
		gpuResponde(respuesta("nitidez", Map.of("intensidad", 1.5), List.of(kernel("convolucion_rgb", 100, 1))));

		servicio.procesar(YO, JPEG, Map.of("filtro", "nitidez", "intensidad", "1.50", "nivel", "ignorado"),
				System.nanoTime()).block();

		ArgumentCaptor<String> pedidos = ArgumentCaptor.forClass(String.class);
		verify(repositorio).crear(any(), any(), eq("nitidez"), pedidos.capture(), anyString());
		assertThat(pedidos.getValue()).isEqualTo("{\"intensidad\":1.5}");
		ArgumentCaptor<RegistroExito> exito = ArgumentCaptor.forClass(RegistroExito.class);
		verify(repositorio).registrarExito(exito.capture(), anyLong());
		assertThat(exito.getValue().parametros()).isEqualTo("{\"intensidad\":1.5}");
	}

	@Test
	void persisteLasMetricasYUnaFilaPorKernelEnSuOrden() {
		gpuResponde(respuesta("laplaciano", Map.of("intensidad", 6.0),
				List.of(kernel("convolucion_gris", 2457600, 1.1), kernel("convolucion_gris", 2457600, 3.36))));

		var r = servicio.procesar(YO, WEBP, Map.of("filtro", "laplaciano"), 0L).block();

		ArgumentCaptor<RegistroExito> captura = ArgumentCaptor.forClass(RegistroExito.class);
		verify(repositorio).registrarExito(captura.capture(), eq(0L));
		RegistroExito e = captura.getValue();
		assertThat(e.id()).isEqualTo(UUID.fromString(r.id()));
		assertThat(e.usuario()).isEqualTo(YO);
		assertThat(e.gpuSolicitudId()).isEqualTo(GPU_ID);
		assertThat(e.ancho()).isEqualTo(1920);
		assertThat(e.alto()).isEqualTo(1280);
		assertThat(e.resultadoClave()).isEqualTo(r.resultadoClave());
		assertThat(e.hilosLanzados()).isEqualTo(4915200);
		assertThat(e.msKernel()).isEqualTo(4.46);
		assertThat(e.msCpuGpu()).isEqualTo(3.3);
		assertThat(e.msGpuCpu()).isEqualTo(3.2);
		assertThat(e.msTotalServicio()).isEqualTo(94.8);
		assertThat(e.tiemposServicio()).contains("\"decodificacion\":46.3", "\"total\":94.8");
		assertThat(e.kernels()).containsExactly(
				new RegistroExito.Kernel(1, "convolucion_gris", 16, 16, 120, 80, 2457600, 1.1),
				new RegistroExito.Kernel(2, "convolucion_gris", 16, 16, 120, 80, 2457600, 3.36));
	}

	@Test
	void unFiltroDeUnKernelRegistraUnaSolaFila() {
		gpuResponde(respuestaMedia());

		servicio.procesar(YO, WEBP, Map.of("filtro", "media"), System.nanoTime()).block();

		ArgumentCaptor<RegistroExito> captura = ArgumentCaptor.forClass(RegistroExito.class);
		verify(repositorio).registrarExito(captura.capture(), anyLong());
		assertThat(captura.getValue().kernels()).hasSize(1);
	}

	@Test
	void elFormatoSeDeterminaPorLosBytesYNoPorLoQueDeclaraElCliente() {
		gpuResponde(respuestaMedia());

		servicio.procesar(YO, PNG, Map.of("filtro", "media"), System.nanoTime()).block();

		verify(gpu).procesar(eq(PNG), eq(FormatoImagen.PNG), eq("media"), any());
	}

	// Validación previa: nada se registra ----------------------------------------------------

	private void nadaSeRegistro() {
		verifyNoInteractions(repositorio, storage, gpu);
	}

	@Test
	void unArchivoQueNoEsImagenResponde415SinRegistrar() {
		StepVerifier.create(procesar("[prueba] texto".getBytes(), Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> assertThat(e).isInstanceOfSatisfying(ErrorApi.class, a -> {
					assertThat(a.estado()).isEqualTo(HttpStatus.UNSUPPORTED_MEDIA_TYPE);
					assertThat(a.codigo()).isEqualTo("formato_no_admitido");
				}))
				.verify();
		nadaSeRegistro();
	}

	@Test
	void unArchivoVacioResponde415SinRegistrar() {
		StepVerifier.create(procesar(new byte[0], Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> assertThat(((ErrorApi) e).codigo()).isEqualTo("formato_no_admitido"))
				.verify();
		nadaSeRegistro();
	}

	@Test
	void masDe25MbResponde413SinRegistrar() {
		byte[] grande = new byte[ProcesamientosService.IMAGEN_MAXIMO_BYTES + 1];
		System.arraycopy(WEBP, 0, grande, 0, WEBP.length);

		StepVerifier.create(procesar(grande, Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> assertThat(e).isInstanceOfSatisfying(ErrorApi.class, a -> {
					assertThat(a.estado()).isEqualTo(HttpStatus.CONTENT_TOO_LARGE);
					assertThat(a.codigo()).isEqualTo("archivo_muy_grande");
				}))
				.verify();
		nadaSeRegistro();
	}

	@Test
	void unFiltroDesconocidoResponde422ConElCampoSinRegistrar() {
		StepVerifier.create(procesar(WEBP, Map.of("filtro", "sepia")))
				.expectErrorSatisfies(e -> assertThat(e).isInstanceOfSatisfying(ErrorApi.class, a -> {
					assertThat(a.estado()).isEqualTo(HttpStatus.UNPROCESSABLE_CONTENT);
					assertThat(a.codigo()).isEqualTo("parametro_invalido");
					assertThat(a.campo()).isEqualTo("filtro");
				}))
				.verify();
		nadaSeRegistro();
	}

	@Test
	void unParametroFueraDeRangoResponde422ConElCampoSinRegistrar() {
		StepVerifier.create(procesar(WEBP, Map.of("filtro", "laplaciano", "intensidad", "11")))
				.expectErrorSatisfies(e -> assertThat(e).isInstanceOfSatisfying(ErrorApi.class, a -> {
					assertThat(a.codigo()).isEqualTo("parametro_invalido");
					assertThat(a.campo()).isEqualTo("intensidad");
				}))
				.verify();
		nadaSeRegistro();
	}

	@Test
	void sinFiltroResponde400SinRegistrar() {
		StepVerifier.create(procesar(WEBP, Map.of()))
				.expectErrorSatisfies(e -> assertThat(((ErrorApi) e).codigo()).isEqualTo("cuerpo_invalido"))
				.verify();
		nadaSeRegistro();
	}

	@Test
	void elFormatoSeRevisaAntesQueElFiltro() {
		StepVerifier.create(procesar("texto".getBytes(), Map.of("filtro", "sepia")))
				.expectErrorSatisfies(e -> assertThat(((ErrorApi) e).codigo()).isEqualTo("formato_no_admitido"))
				.verify();
	}

	@Test
	void siNoSePuedeRegistrarLaSolicitudNoSeTocaStorageNiLaGpu() {
		when(repositorio.crear(any(), any(), anyString(), anyString(), anyString()))
				.thenReturn(Mono.error(new IllegalStateException("base caída")));

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectError(IllegalStateException.class)
				.verify();
		verifyNoInteractions(storage, gpu);
		verify(repositorio, never()).marcarFallo(any(), any(), any(), anyString(), anyString());
	}

	// Falla del servicio de GPU ----------------------------------------------------------------

	@Test
	void unErrorDelServicioDejaElProcesamientoEnFalloConSuCodigoYElIdDeLaSolicitud() {
		when(gpu.procesar(any(), any(), anyString(), any())).thenReturn(Mono.error(new ErrorGpu(
				HttpStatus.UNPROCESSABLE_CONTENT, "imagen_muy_pequena", "La imagen es demasiado pequeña",
				"imagen_muy_pequena", "El lado menor mide 32 px", GPU_ID)));

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> {
					ErrorProcesamiento ep = esErrorProcesamiento(e, HttpStatus.UNPROCESSABLE_CONTENT, "imagen_muy_pequena");
					verify(repositorio).marcarFallo(UUID.fromString(ep.procesamientoId()), YO, GPU_ID,
							"imagen_muy_pequena", "El lado menor mide 32 px");
				})
				.verify();

		ningunaFilaDeExito();
		verify(gpu, never()).descargarResultado(anyString());
		verify(storage, never()).subir(eq("resultados"), anyString(), any(), any());
	}

	@Test
	void conLaGpuCaidaResponde503YDejaElFalloConElCodigoDelBackend() {
		when(gpu.procesar(any(), any(), anyString(), any())).thenReturn(Mono.error(new ErrorGpu(
				HttpStatus.SERVICE_UNAVAILABLE, "gpu_no_disponible", "El servicio de filtros no está disponible",
				null, null)));

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> {
					ErrorProcesamiento ep = esErrorProcesamiento(e, HttpStatus.SERVICE_UNAVAILABLE, "gpu_no_disponible");
					verify(repositorio).marcarFallo(UUID.fromString(ep.procesamientoId()), YO, null,
							"gpu_no_disponible", "El servicio de filtros no está disponible");
				})
				.verify();
		ningunaFilaDeExito();
	}

	@Test
	void unaColaLlenaSeRegistraYSeResponde429() {
		when(gpu.procesar(any(), any(), anyString(), any())).thenReturn(Mono.error(new ErrorGpu(
				HttpStatus.TOO_MANY_REQUESTS, "cola_llena", "saturado", "cola_llena", "Cola llena", GPU_ID)));

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> esErrorProcesamiento(e, HttpStatus.TOO_MANY_REQUESTS, "cola_llena"))
				.verify();
		verify(repositorio).marcarFallo(any(), eq(YO), eq(GPU_ID), eq("cola_llena"), eq("Cola llena"));
	}

	@Test
	void unErrorDelServicioSinIdDejaElIdDeLaFilaNulo() {
		when(gpu.procesar(any(), any(), anyString(), any())).thenReturn(Mono.error(new ErrorGpu(
				HttpStatus.BAD_GATEWAY, "error_procesamiento", "falló", "error_interno", "Error interno", null)));

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> esErrorProcesamiento(e, HttpStatus.BAD_GATEWAY, "error_procesamiento"))
				.verify();
		verify(repositorio).marcarFallo(any(), eq(YO), isNull(), eq("error_interno"), eq("Error interno"));
	}

	@Test
	void unTiempoAgotadoSinRespuestaDelServicioDejaElIdDeLaFilaNulo() {
		when(gpu.procesar(any(), any(), anyString(), any())).thenReturn(Mono.error(new ErrorGpu(
				HttpStatus.GATEWAY_TIMEOUT, "tiempo_agotado", "no respondió a tiempo", null, null)));

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> esErrorProcesamiento(e, HttpStatus.GATEWAY_TIMEOUT, "tiempo_agotado"))
				.verify();
		verify(repositorio).marcarFallo(any(), eq(YO), isNull(), eq("tiempo_agotado"), anyString());
	}

	@Test
	void guardaElCodigoDelServicioAunqueSeResponda502() {
		when(gpu.procesar(any(), any(), anyString(), any())).thenReturn(Mono.error(new ErrorGpu(
				HttpStatus.BAD_GATEWAY, "error_procesamiento", "falló", "error_cuda", "Fallo CUDA")));

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> esErrorProcesamiento(e, HttpStatus.BAD_GATEWAY, "error_procesamiento"))
				.verify();
		verify(repositorio).marcarFallo(any(), eq(YO), isNull(), eq("error_cuda"), eq("Fallo CUDA"));
	}

	@Test
	void unaRespuestaSinKernelsNiTiemposSeTrataComoErrorDelServicio() {
		RespuestaGpu sinKernels = new RespuestaGpu(GPU_ID, "ok", "media", Map.of(), 10, 10,
				new RespuestaGpu.Metricas(List.of(16, 16), List.of(1, 1), 100, 1, 1, 1, List.of()),
				Map.of("total", 1.0), "/api/resultados/" + GPU_ID);
		gpuResponde(sinKernels);

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> esErrorProcesamiento(e, HttpStatus.BAD_GATEWAY, "error_procesamiento"))
				.verify();
		ningunaFilaDeExito();
		verify(gpu, never()).descargarResultado(anyString());
		// El servicio sí respondió: la fila conserva su identificador.
		verify(repositorio).marcarFallo(any(), eq(YO), eq(GPU_ID), eq("error_procesamiento"), anyString());
	}

	@Test
	void unResultadoQueNoEsJpegSeRechazaSinSubirlo() {
		gpuResponde(respuestaMedia());
		when(gpu.descargarResultado(GPU_ID)).thenReturn(Mono.just(PNG));

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> esErrorProcesamiento(e, HttpStatus.BAD_GATEWAY, "error_procesamiento"))
				.verify();
		verify(storage, never()).subir(eq("resultados"), anyString(), any(), any());
		ningunaFilaDeExito();
	}

	@Test
	void unaFallaAlDescargarElResultadoConservaElIdDelServicio() {
		gpuResponde(respuestaMedia());
		when(gpu.descargarResultado(GPU_ID)).thenReturn(Mono.error(new ErrorGpu(HttpStatus.GATEWAY_TIMEOUT,
				"tiempo_agotado", "no respondió a tiempo", null, null)));

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> esErrorProcesamiento(e, HttpStatus.GATEWAY_TIMEOUT, "tiempo_agotado"))
				.verify();
		verify(repositorio).marcarFallo(any(), eq(YO), eq(GPU_ID), eq("tiempo_agotado"), anyString());
	}

	// Falla de Storage ---------------------------------------------------------------------------

	@Test
	void siFallaLaSubidaDelOriginalNoSeLlamaALaGpuYQuedaEnFallo() {
		when(storage.subir(eq("originales"), anyString(), any(), any())).thenReturn(Mono.error(
				new ErrorApi(HttpStatus.BAD_GATEWAY, "storage_no_disponible", "Storage no está disponible")));

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> {
					ErrorProcesamiento ep = esErrorProcesamiento(e, HttpStatus.BAD_GATEWAY, "storage_no_disponible");
					verify(repositorio).marcarFallo(UUID.fromString(ep.procesamientoId()), YO, null,
							"storage_no_disponible", "Storage no está disponible");
				})
				.verify();
		verifyNoInteractions(gpu);
		ningunaFilaDeExito();
	}

	@Test
	void siFallaLaSubidaDelResultadoQuedaEnFalloConElIdDelServicioYSeLimpiaElArchivo() {
		gpuResponde(respuestaMedia());
		when(storage.subir(eq("resultados"), anyString(), any(), any())).thenReturn(Mono.error(
				new ErrorApi(HttpStatus.BAD_GATEWAY, "storage_no_disponible", "Storage no está disponible")));

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> {
					ErrorProcesamiento ep = esErrorProcesamiento(e, HttpStatus.BAD_GATEWAY, "storage_no_disponible");
					verify(repositorio).marcarFallo(UUID.fromString(ep.procesamientoId()), YO, GPU_ID,
							"storage_no_disponible", "Storage no está disponible");
					verify(storage).eliminar("resultados", List.of(YO + "/" + ep.procesamientoId() + ".jpg"));
				})
				.verify();
		ningunaFilaDeExito();
	}

	@Test
	void siNoSePuedeFirmarUnaUrlQuedaEnFalloYNoSeGuardanMetricas() {
		gpuResponde(respuestaMedia());
		when(storage.firmarUrl(eq("resultados"), anyString())).thenReturn(Mono.error(
				new ErrorApi(HttpStatus.BAD_GATEWAY, "storage_no_disponible", "Storage no devolvió la URL firmada")));

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> esErrorProcesamiento(e, HttpStatus.BAD_GATEWAY, "storage_no_disponible"))
				.verify();
		ningunaFilaDeExito();
		verify(storage).eliminar(eq("resultados"), any());
	}

	// Falla de la base de datos ------------------------------------------------------------------

	@Test
	void siFallaLaTransaccionDeMetricasQuedaEnFalloConError500SinDetalleInterno() {
		gpuResponde(respuestaMedia());
		when(repositorio.registrarExito(any(), anyLong()))
				.thenReturn(Mono.error(new IllegalStateException("violación de restricción org.postgresql clave=x")));

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> {
					ErrorProcesamiento ep = esErrorProcesamiento(e, HttpStatus.INTERNAL_SERVER_ERROR, "error_interno");
					assertThat(ep.getMessage()).doesNotContain("org.postgresql", "clave");
					verify(repositorio).marcarFallo(UUID.fromString(ep.procesamientoId()), YO, GPU_ID, "error_interno",
							"Ocurrió un error inesperado");
				})
				.verify();
		verify(storage).eliminar(eq("resultados"), any());
	}

	@Test
	void siNoSePuedeRegistrarElFalloSeRespondeConElErrorOriginal() {
		when(gpu.procesar(any(), any(), anyString(), any())).thenReturn(Mono.error(new ErrorGpu(
				HttpStatus.SERVICE_UNAVAILABLE, "gpu_no_disponible", "no disponible", null, null)));
		when(repositorio.marcarFallo(any(), any(), any(), anyString(), anyString()))
				.thenReturn(Mono.error(new IllegalStateException("base caída")));

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectErrorSatisfies(e -> esErrorProcesamiento(e, HttpStatus.SERVICE_UNAVAILABLE, "gpu_no_disponible"))
				.verify();
	}

	// Cancelación ----------------------------------------------------------------------------------

	@Test
	void siSeCancelaLaSolicitudElProcesamientoNoQuedaEnAplicando() {
		when(gpu.procesar(any(), any(), anyString(), any())).thenReturn(Mono.never());

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectSubscription()
				.thenAwait()
				.thenCancel()
				.verify();

		verify(repositorio).marcarFallo(any(), eq(YO), isNull(), eq("solicitud_cancelada"), anyString());
		ningunaFilaDeExito();
	}

	@Test
	void siSeCancelaMientrasSeInsertaLaFilaLaFilaSeCierraComoCancelada() {
		Sinks.One<Instant> insercion = Sinks.one();
		AtomicBoolean cancelada = new AtomicBoolean();
		when(repositorio.crear(any(), any(), anyString(), anyString(), anyString()))
				.thenReturn(insercion.asMono().doOnCancel(() -> cancelada.set(true)));

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectSubscription()
				.thenCancel()
				.verify();

		// El INSERT sigue en vuelo: no se cancela y todavía no hay fila que cerrar.
		assertThat(cancelada).isFalse();
		verify(repositorio, never()).marcarFallo(any(), any(), any(), anyString(), anyString());

		insercion.tryEmitValue(CREADO);

		// La fila existe desde este momento y se cierra sin pasar por Storage ni por la GPU.
		verify(repositorio).marcarFallo(any(), eq(YO), isNull(), eq("solicitud_cancelada"), anyString());
		verifyNoInteractions(storage, gpu);
		ningunaFilaDeExito();
	}

	@Test
	void siSeCancelaYElInsertFallaNoHayNadaQueCerrar() {
		Sinks.One<Instant> insercion = Sinks.one();
		when(repositorio.crear(any(), any(), anyString(), anyString(), anyString())).thenReturn(insercion.asMono());

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media"))).expectSubscription().thenCancel().verify();
		insercion.tryEmitError(new IllegalStateException("base caída"));

		verify(repositorio, never()).marcarFallo(any(), any(), any(), anyString(), anyString());
		verifyNoInteractions(storage, gpu);
	}

	@Test
	void laTransaccionDeMetricasNoSeCancelaConLaSolicitudYElProcesamientoTerminaEnLista() {
		gpuResponde(respuestaMedia());
		Sinks.One<Double> transaccion = Sinks.one();
		AtomicBoolean cancelada = new AtomicBoolean();
		when(repositorio.registrarExito(any(), anyLong())).thenReturn(transaccion.asMono().doOnCancel(() -> cancelada.set(true)));
		// La fila ya no está en aplicando cuando termina la transacción: marcarFallo no modifica nada.
		when(repositorio.marcarFallo(any(), any(), any(), anyString(), anyString())).thenReturn(Mono.just(0L));

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media")))
				.expectSubscription()
				.thenAwait()
				.thenCancel()
				.verify();

		assertThat(cancelada).as("la transacción no debe cancelarse a la mitad").isFalse();
		// Si la fila ya no estaba en aplicando, el cierre no elimina un resultado que quedó listo.
		verify(storage, never()).eliminar(anyString(), any());
		transaccion.tryEmitValue(12.5);
		assertThat(cancelada).isFalse();
	}

	@Test
	void unaCancelacionConElResultadoSubidoLoEliminaSoloSiLaFilaSeCerroComoFallo() {
		gpuResponde(respuestaMedia());
		when(repositorio.registrarExito(any(), anyLong())).thenReturn(Mono.never());

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media"))).expectSubscription().thenAwait().thenCancel().verify();

		verify(repositorio).marcarFallo(any(), eq(YO), eq(GPU_ID), eq("solicitud_cancelada"), anyString());
		verify(storage).eliminar(eq("resultados"), any());
	}

	@Test
	void elCierreDelFalloNoSeCancelaConLaSolicitud() {
		when(gpu.procesar(any(), any(), anyString(), any())).thenReturn(Mono.error(new ErrorGpu(
				HttpStatus.SERVICE_UNAVAILABLE, "gpu_no_disponible", "no disponible", null, null)));
		Sinks.One<Long> cierre = Sinks.one();
		AtomicBoolean cancelado = new AtomicBoolean();
		when(repositorio.marcarFallo(any(), any(), any(), anyString(), anyString()))
				.thenReturn(cierre.asMono().doOnCancel(() -> cancelado.set(true)));

		StepVerifier.create(procesar(WEBP, Map.of("filtro", "media"))).expectSubscription().thenCancel().verify();

		assertThat(cancelado).isFalse();
		cierre.tryEmitValue(1L);
	}

	@Test
	void cadaSolicitudUsaSusPropiosIdentificadores() {
		gpuResponde(respuestaMedia());

		var a = servicio.procesar(YO, WEBP, Map.of("filtro", "media"), System.nanoTime()).block();
		var b = servicio.procesar(YO, WEBP, Map.of("filtro", "media"), System.nanoTime()).block();

		assertThat(a.id()).isNotEqualTo(b.id());
		assertThat(a.originalClave()).isNotEqualTo(b.originalClave());
	}
}
