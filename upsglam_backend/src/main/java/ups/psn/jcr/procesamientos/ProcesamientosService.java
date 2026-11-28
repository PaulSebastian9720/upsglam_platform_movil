package ups.psn.jcr.procesamientos;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Mono;
import tools.jackson.databind.json.JsonMapper;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.comun.FormatoImagen;
import ups.psn.jcr.integracion.ClienteGpu;
import ups.psn.jcr.integracion.ClienteStorage;
import ups.psn.jcr.integracion.ErrorGpu;
import ups.psn.jcr.integracion.RespuestaGpu;
import ups.psn.jcr.procesamientos.dto.ProcesamientoRespuesta;

/**
 * Flujo de un procesamiento (arquitectura.md §4): valida la entrada, registra la solicitud, guarda
 * el original, aplica el filtro en el servicio de GPU, guarda el resultado y persiste las métricas.
 *
 * <p>Una entrada inválida se rechaza sin registrar nada. Desde que la solicitud se registra, toda
 * falla (GPU, Storage, base de datos) deja el procesamiento en {@code fallo} con su código y la
 * respuesta lleva el {@code procesamientoId}; ningún intento fallido se presenta como exitoso.
 */
@Service
public class ProcesamientosService {

	/** Tamaño máximo de la imagen: el del servicio de GPU y el del bucket {@code originales}. */
	public static final int IMAGEN_MAXIMO_BYTES = 25 * 1024 * 1024;

	static final String BUCKET_ORIGINALES = "originales";
	static final String BUCKET_RESULTADOS = "resultados";
	static final String ESTADO_LISTA = "lista";
	static final String CODIGO_CANCELADO = "solicitud_cancelada";

	/** Se guarda como máximo este texto del detalle del error, para no llenar la fila. */
	private static final int DETALLE_MAXIMO = 500;

	private static final Logger registro = LoggerFactory.getLogger(ProcesamientosService.class);

	private final ProcesamientosRepository repositorio;
	private final ClienteStorage storage;
	private final ClienteGpu gpu;
	private final ValidadorFiltros validador;
	private final JsonMapper json;

	public ProcesamientosService(ProcesamientosRepository repositorio, ClienteStorage storage, ClienteGpu gpu,
			ValidadorFiltros validador, JsonMapper json) {
		this.repositorio = repositorio;
		this.storage = storage;
		this.gpu = gpu;
		this.validador = validador;
		this.json = json;
	}

	/**
	 * Procesa una imagen para el usuario del token.
	 *
	 * @param imagen      contenido recibido, aún sin validar
	 * @param campos      partes de texto del formulario: {@code filtro} y los parámetros
	 * @param inicioNanos instante de recepción ({@link System#nanoTime()}), origen de {@code ms_total_api}
	 * @return el procesamiento en estado {@code lista}, o un error; si la solicitud llegó a
	 *         registrarse, un {@link ErrorProcesamiento} con el id del intento
	 */
	public Mono<ProcesamientoRespuesta> procesar(UUID actor, byte[] imagen, Map<String, String> campos,
			long inicioNanos) {
		return Mono.defer(() -> {
			if (imagen.length > IMAGEN_MAXIMO_BYTES) {
				return Mono.error(new ErrorApi(HttpStatus.CONTENT_TOO_LARGE, "archivo_muy_grande",
						"La imagen admite hasta 25 MB"));
			}
			FormatoImagen formato = FormatoImagen.detectar(imagen).orElse(null);
			if (formato == null) {
				return Mono.error(new ErrorApi(HttpStatus.UNSUPPORTED_MEDIA_TYPE, "formato_no_admitido",
						"La imagen debe ser JPG, PNG o WEBP"));
			}
			SolicitudFiltro solicitud = validador.validar(campos.get("filtro"), campos);
			Intento intento = new Intento(UUID.randomUUID(), actor, solicitud, formato, inicioNanos);
			// El registro no depende de la suscripción de la aplicación: si esta cancela mientras la
			// fila se inserta, el INSERT termina igual y la cancelación la cierra después.
			Mono<Instant> registro = protegido(repositorio.crear(intento.id, actor, solicitud.filtro(),
					json(parametrosPedidos(solicitud)), intento.claveOriginal()));
			return registro
					.flatMap(creado -> ejecutar(intento, imagen, creado))
					.doOnCancel(() -> cancelar(intento, registro));
		});
	}

	/**
	 * Ejecuta la operación aunque quien la pidió deje de esperarla y comparte su resultado. Se usa
	 * en los pasos que modifican el historial: cancelarlos a la mitad dejaría una fila sin cerrar o
	 * una transacción abierta.
	 */
	private static <T> Mono<T> protegido(Mono<T> operacion) {
		Mono<T> compartida = operacion.cache();
		compartida.subscribe(valor -> {
		}, error -> {
		});
		return compartida;
	}

	private Mono<ProcesamientoRespuesta> ejecutar(Intento intento, byte[] imagen, Instant creado) {
		return storage.subir(BUCKET_ORIGINALES, intento.rutaOriginal(), intento.formato.tipo(), imagen)
				.then(Mono.defer(() -> gpu.procesar(imagen, intento.formato, intento.solicitud.filtro(),
						intento.solicitud.parametros())))
				.flatMap(respuesta -> {
					comprobar(respuesta);
					intento.gpuSolicitudId = respuesta.id();
					return gpu.descargarResultado(respuesta.id())
							.flatMap(resultado -> guardarResultado(intento, resultado).thenReturn(respuesta));
				})
				.flatMap(respuesta -> Mono
						.zip(storage.firmarUrl(BUCKET_ORIGINALES, intento.rutaOriginal()),
								storage.firmarUrl(BUCKET_RESULTADOS, intento.rutaResultado()))
						.flatMap(urls -> protegido(repositorio.registrarExito(registroExito(intento, respuesta),
								intento.inicioNanos))
								.map(msTotalApi -> {
									registrarFin(intento, ESTADO_LISTA, msTotalApi);
									return aRespuesta(intento, respuesta, urls.getT1(), urls.getT2(), creado);
								})))
				.onErrorResume(error -> fallar(intento, error));
	}

	/** Comprueba que el resultado sea un JPEG y lo guarda en el bucket de resultados. */
	private Mono<Void> guardarResultado(Intento intento, byte[] resultado) {
		if (FormatoImagen.detectar(resultado).orElse(null) != FormatoImagen.JPEG) {
			return Mono.error(erroneo("El servicio de filtros devolvió un resultado que no es un JPEG"));
		}
		intento.resultadoEnviado = true;
		return storage.subir(BUCKET_RESULTADOS, intento.rutaResultado(), MediaType.IMAGE_JPEG, resultado);
	}

	/**
	 * Comprueba que la respuesta del servicio traiga todo lo que se persiste: las métricas con al
	 * menos un kernel de dos dimensiones, el tiempo total y el tamaño de la imagen.
	 */
	private static void comprobar(RespuestaGpu respuesta) {
		RespuestaGpu.Metricas metricas = respuesta.metricas();
		boolean completa = metricas != null && metricas.hilosLanzados() > 0 && metricas.kernels() != null
				&& !metricas.kernels().isEmpty() && metricas.kernels().stream().allMatch(ProcesamientosService::kernelCompleto)
				&& respuesta.tiemposMs() != null && respuesta.tiemposMs().get("total") != null
				&& respuesta.ancho() > 0 && respuesta.alto() > 0 && respuesta.parametros() != null;
		if (!completa) {
			throw erroneo("El servicio de filtros devolvió métricas incompletas");
		}
	}

	private static boolean kernelCompleto(RespuestaGpu.Kernel kernel) {
		return kernel.kernel() != null && kernel.bloque() != null && kernel.bloque().size() >= 2
				&& kernel.grid() != null && kernel.grid().size() >= 2;
	}

	private RegistroExito registroExito(Intento intento, RespuestaGpu respuesta) {
		RespuestaGpu.Metricas metricas = respuesta.metricas();
		List<RegistroExito.Kernel> kernels = new ArrayList<>();
		for (RespuestaGpu.Kernel kernel : metricas.kernels()) {
			kernels.add(new RegistroExito.Kernel(kernels.size() + 1, kernel.kernel(), kernel.bloque().get(0),
					kernel.bloque().get(1), kernel.grid().get(0), kernel.grid().get(1), kernel.hilos(), kernel.ms()));
		}
		return new RegistroExito(intento.id, intento.actor, respuesta.id(), json(respuesta.parametros()),
				respuesta.ancho(), respuesta.alto(), intento.claveResultado(), metricas.hilosLanzados(),
				metricas.msKernel(), metricas.msCpuGpu(), metricas.msGpuCpu(), respuesta.tiemposMs().get("total"),
				json(respuesta.tiemposMs()), kernels);
	}

	private static ProcesamientoRespuesta aRespuesta(Intento intento, RespuestaGpu respuesta, String originalUrl,
			String resultadoUrl, Instant creado) {
		return new ProcesamientoRespuesta(intento.id.toString(), intento.solicitud.filtro(), respuesta.parametros(),
				ESTADO_LISTA, originalUrl, intento.claveOriginal(), resultadoUrl, intento.claveResultado(),
				creado.truncatedTo(ChronoUnit.SECONDS));
	}

	// Fallos -------------------------------------------------------------------------------------

	/**
	 * Pasa el procesamiento a {@code fallo}, elimina el resultado si ya se había subido y devuelve el
	 * error con el {@code procesamientoId}. Que no pueda registrarse el fallo no cambia la respuesta.
	 * El cierre se completa aunque la aplicación cancele mientras tanto.
	 */
	private Mono<ProcesamientoRespuesta> fallar(Intento intento, Throwable error) {
		ErrorApi api = aErrorApi(error);
		if (!(error instanceof ErrorApi)) {
			registro.error("Falla inesperada en el procesamiento {}", intento.id, error);
		}
		String codigo = api instanceof ErrorGpu gpuError && gpuError.codigoServicio() != null
				? gpuError.codigoServicio() : api.codigo();
		String detalle = api instanceof ErrorGpu gpuError && gpuError.detalleServicio() != null
				? gpuError.detalleServicio() : api.getMessage();
		return protegido(registrarFallo(intento, codigo, detalle))
				.then(Mono.error(new ErrorProcesamiento(api, intento.id.toString())));
	}

	/**
	 * La aplicación cerró la conexión antes de terminar: el intento no puede quedar en
	 * {@code aplicando}. Espera a que termine el registro de la fila, que continúa aunque se cancele,
	 * y la cierra como {@code fallo}. Si el resultado ya se estaba guardando en la base de datos,
	 * esa transacción también continúa y el procesamiento termina en {@code lista}.
	 */
	private void cancelar(Intento intento, Mono<Instant> registroDeLaFila) {
		registroDeLaFila
				.then(Mono.defer(() -> registrarFallo(intento, CODIGO_CANCELADO,
						"La solicitud se canceló antes de terminar")))
				.subscribe(null, error -> registro.warn("No se pudo registrar la cancelación de {}", intento.id));
	}

	/**
	 * Marca el fallo y, solo si la fila seguía en {@code aplicando}, elimina el resultado ya subido y
	 * registra el cierre. Si otro paso la había terminado, no se toca nada.
	 */
	private Mono<Void> registrarFallo(Intento intento, String codigo, String detalle) {
		String texto = detalle == null ? codigo : detalle.substring(0, Math.min(detalle.length(), DETALLE_MAXIMO));
		return repositorio.marcarFallo(intento.id, intento.actor, intento.gpuSolicitudId, codigo, texto)
				.onErrorResume(error -> {
					registro.error("No se pudo registrar el fallo del procesamiento {}", intento.id, error);
					return Mono.just(0L);
				})
				.flatMap(filas -> {
					if (filas == 0) {
						return Mono.<Void>empty();
					}
					registrarFin(intento, "fallo", intento.msTranscurridos());
					return !intento.resultadoEnviado ? Mono.<Void>empty()
							: storage.eliminar(BUCKET_RESULTADOS, List.of(intento.rutaResultado()))
									.onErrorResume(error -> {
										registro.warn("No se pudo eliminar el resultado del procesamiento {}", intento.id);
										return Mono.empty();
									});
				});
	}

	private static ErrorApi aErrorApi(Throwable error) {
		return error instanceof ErrorApi api ? api
				: new ErrorApi(HttpStatus.INTERNAL_SERVER_ERROR, "error_interno", "Ocurrió un error inesperado");
	}

	private static ErrorGpu erroneo(String detalle) {
		return new ErrorGpu(HttpStatus.BAD_GATEWAY, "error_procesamiento", detalle, null, null);
	}

	/** Una línea por procesamiento, para cruzarla con los registros del servicio de GPU. Sin URL ni claves. */
	private static void registrarFin(Intento intento, String estado, double msTotalApi) {
		registro.info("Procesamiento procesamientoId={} gpuSolicitudId={} usuario={} filtro={} estado={} ms_total_api={}",
				intento.id, intento.gpuSolicitudId == null ? "-" : intento.gpuSolicitudId, intento.actor,
				intento.solicitud.filtro(), estado, Math.round(msTotalApi * 10) / 10.0);
	}

	// JSON ---------------------------------------------------------------------------------------

	/** Parámetros pedidos: los números se guardan como números, igual que los aplicados. */
	private static Map<String, Object> parametrosPedidos(SolicitudFiltro solicitud) {
		Map<String, Object> pedidos = new LinkedHashMap<>();
		solicitud.parametros().forEach((nombre, valor) -> pedidos.put(nombre, numeroOTexto(valor)));
		return pedidos;
	}

	private static Object numeroOTexto(String valor) {
		try {
			return new BigDecimal(valor);
		} catch (NumberFormatException e) {
			return valor;
		}
	}

	private String json(Object valor) {
		return json.writeValueAsString(valor);
	}

	/** Estado de una solicitud en curso; cada solicitud tiene el suyo. */
	private static final class Intento {

		final UUID id;
		final UUID actor;
		final SolicitudFiltro solicitud;
		final FormatoImagen formato;
		final long inicioNanos;
		volatile String gpuSolicitudId;
		volatile boolean resultadoEnviado;

		Intento(UUID id, UUID actor, SolicitudFiltro solicitud, FormatoImagen formato, long inicioNanos) {
			this.id = id;
			this.actor = actor;
			this.solicitud = solicitud;
			this.formato = formato;
			this.inicioNanos = inicioNanos;
		}

		/** Ruta dentro del bucket {@code originales}. */
		String rutaOriginal() {
			return actor + "/" + id + "." + formato.extension();
		}

		/** Ruta dentro del bucket {@code resultados}. */
		String rutaResultado() {
			return actor + "/" + id + ".jpg";
		}

		String claveOriginal() {
			return BUCKET_ORIGINALES + "/" + rutaOriginal();
		}

		String claveResultado() {
			return BUCKET_RESULTADOS + "/" + rutaResultado();
		}

		double msTranscurridos() {
			return (System.nanoTime() - inicioNanos) / 1_000_000.0;
		}
	}
}
