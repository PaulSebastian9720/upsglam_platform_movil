package ups.psn.jcr.integracion;

import java.util.Map;
import java.util.Optional;
import java.util.concurrent.TimeoutException;
import java.util.regex.Pattern;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.client.MultipartBodyBuilder;
import org.springframework.stereotype.Component;
import org.springframework.web.reactive.function.BodyInserters;
import org.springframework.web.reactive.function.client.ClientResponse;
import org.springframework.web.reactive.function.client.WebClient;
import org.springframework.web.reactive.function.client.WebClientRequestException;
import reactor.core.publisher.Mono;
import reactor.netty.http.client.PrematureCloseException;
import reactor.util.retry.Retry;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.comun.FormatoImagen;
import ups.psn.jcr.config.GpuPropiedades;

/**
 * Cliente del servicio de GPU. Traduce cada respuesta del servicio y cada falla de conexión al
 * {@link ErrorGpu} que corresponde según api.md §3; qué se registra y qué se informa a la
 * aplicación lo decide quien lo usa.
 *
 * <p>Nunca bloquea: cada operación devuelve un {@code Mono} con un tiempo máximo explícito
 * ({@code upsglam.gpu.tiempo-*}). El cuerpo del error del servicio solo se lee por su código
 * ({@code error}); su texto se conserva en {@link ErrorGpu#detalleServicio()} y no se propaga.
 */
@Component
public class ClienteGpu {

	private static final Logger registro = LoggerFactory.getLogger(ClienteGpu.class);

	/** Cabecera con la que el servicio identifica cada solicitud; coincide con el {@code id} del cuerpo. */
	private static final String CABECERA_SOLICITUD = "X-Request-Id";

	/** El identificador de una solicitud es un UUID sin guiones; se comprueba antes de armar la ruta. */
	private static final Pattern IDENTIFICADOR = Pattern.compile("[A-Za-z0-9-]{1,64}");

	private final WebClient cliente;
	private final GpuPropiedades propiedades;

	public ClienteGpu(@Qualifier("clienteWebGpu") WebClient clienteWebGpu, GpuPropiedades propiedades) {
		this.cliente = clienteWebGpu;
		this.propiedades = propiedades;
	}

	/**
	 * Consulta {@code GET /api/salud} del servicio. Emite {@code true} solo si responde con un
	 * estado 2xx; un estado de error (503 sin GPU), un servicio inaccesible o una demora superior
	 * al tiempo de salud emiten {@code false}. Nunca termina con error.
	 */
	public Mono<Boolean> disponible() {
		return cliente.get().uri("/api/salud")
				.exchangeToMono(respuesta -> respuesta.releaseBody()
						.thenReturn(respuesta.statusCode().is2xxSuccessful()))
				.timeout(propiedades.tiempoSalud())
				.onErrorResume(error -> {
					registro.warn("El servicio de GPU no responde: {}", error.getClass().getSimpleName());
					return Mono.just(false);
				});
	}

	/**
	 * Envía la imagen con {@code POST /api/procesar} (multipart) y devuelve la respuesta con las
	 * métricas.
	 *
	 * @param imagen     contenido de la imagen, ya validado
	 * @param formato    formato detectado de la imagen
	 * @param filtro     filtro ya validado con el catálogo
	 * @param parametros parámetros del filtro ya validados; los omitidos toman su valor por defecto
	 * @return la respuesta del servicio, o un {@link ErrorGpu} (el que corresponde a cada código de
	 *         api.md §3) si falla
	 */
	public Mono<RespuestaGpu> procesar(byte[] imagen, FormatoImagen formato, String filtro,
			Map<String, String> parametros) {
		return Mono.defer(() -> {
			MultipartBodyBuilder cuerpo = new MultipartBodyBuilder();
			cuerpo.part("imagen", new ByteArrayResource(imagen))
					.filename("imagen." + formato.extension())
					.contentType(formato.tipo());
			cuerpo.part("filtro", filtro);
			parametros.forEach(cuerpo::part);
			return cliente.post().uri("/api/procesar")
					.contentType(MediaType.MULTIPART_FORM_DATA)
					.body(BodyInserters.fromMultipartData(cuerpo.build()))
					.exchangeToMono(this::leerProcesamiento)
					.timeout(propiedades.tiempoProcesar());
		})
				.onErrorMap(ClienteGpu::traducirFalla)
				.doOnError(error -> registrarFalla("procesar", error));
	}

	/**
	 * Descarga la imagen procesada con {@code GET /api/resultados/{id}}. El resultado se conserva
	 * en el servicio solo unos minutos, por lo que debe descargarse de inmediato.
	 *
	 * <p>Si la conexión se cierra antes de recibir la respuesta (el servicio cerró una conexión
	 * inactiva que el cliente aún reutilizaba), la descarga se repite una vez en otra conexión; es
	 * una lectura y repetirla no tiene efectos.
	 *
	 * @param id identificador devuelto por {@link #procesar}
	 */
	public Mono<byte[]> descargarResultado(String id) {
		return Mono.defer(() -> {
			if (id == null || !IDENTIFICADOR.matcher(id).matches()) {
				return Mono.<byte[]>error(erroneo("El servicio devolvió un identificador no válido"));
			}
			return cliente.get().uri("/api/resultados/{id}", id)
					.exchangeToMono(this::leerResultado)
					.retryWhen(Retry.max(1).filter(ClienteGpu::conexionCerradaAntesDeResponder)
							.onRetryExhaustedThrow((especificacion, senal) -> senal.failure()))
					.timeout(propiedades.tiempoDescarga());
		})
				.onErrorMap(ClienteGpu::traducirFalla)
				.doOnError(error -> registrarFalla("descargar", error));
	}

	/** Indica si la causa de la falla es una conexión que se cerró antes de recibir la respuesta. */
	private static boolean conexionCerradaAntesDeResponder(Throwable error) {
		for (Throwable causa = error; causa != null; causa = causa.getCause() == causa ? null : causa.getCause()) {
			if (causa instanceof PrematureCloseException) {
				return true;
			}
		}
		return false;
	}

	private Mono<RespuestaGpu> leerProcesamiento(ClientResponse respuesta) {
		if (respuesta.statusCode().isError()) {
			return fallo(respuesta, true);
		}
		return respuesta.bodyToMono(RespuestaGpu.class)
				.flatMap(cuerpo -> cuerpo.id() == null || cuerpo.metricas() == null || !"ok".equals(cuerpo.estado())
						? Mono.<RespuestaGpu>error(erroneo("El servicio devolvió una respuesta incompleta"))
						: Mono.just(cuerpo));
	}

	private Mono<byte[]> leerResultado(ClientResponse respuesta) {
		if (respuesta.statusCode().isError()) {
			return fallo(respuesta, false);
		}
		return respuesta.bodyToMono(byte[].class)
				.switchIfEmpty(Mono.error(erroneo("El servicio devolvió un resultado vacío")));
	}

	/**
	 * Lee el cuerpo de error del servicio y lo traduce; un cuerpo ilegible se trata como ausente.
	 *
	 * @param conservarId {@code true} en el procesamiento, cuya solicitud es la que se registra; en la
	 *                    descarga el servicio asigna otro identificador, que no identifica el procesamiento
	 */
	private static <T> Mono<T> fallo(ClientResponse respuesta, boolean conservarId) {
		int estado = respuesta.statusCode().value();
		String cabecera = respuesta.headers().asHttpHeaders().getFirst(CABECERA_SOLICITUD);
		return respuesta.bodyToMono(ErrorServicio.class)
				.map(Optional::of)
				.onErrorResume(error -> Mono.just(Optional.empty()))
				.defaultIfEmpty(Optional.empty())
				.flatMap(cuerpo -> Mono.error(traducir(estado, cuerpo.map(ErrorServicio::error).orElse(null),
						cuerpo.map(ErrorServicio::detalle).orElse(null),
						!conservarId ? null : identificador(cabecera, cuerpo.map(ErrorServicio::id).orElse(null)))));
	}

	/**
	 * Identificador de la solicitud: la cabecera {@code X-Request-Id} y, si falta, el {@code id} del
	 * cuerpo. Un valor ausente o con caracteres que no sean de un identificador del servicio se
	 * descarta, porque se guarda en la fila y se escribe en los registros.
	 */
	private static String identificador(String cabecera, String cuerpo) {
		for (String candidato : new String[] { cabecera, cuerpo }) {
			if (candidato != null && IDENTIFICADOR.matcher(candidato).matches()) {
				return candidato;
			}
		}
		return null;
	}

	/**
	 * Traduce un error del servicio al del backend (api.md §3). Si el código no se conoce, la
	 * respuesta se decide por el estado HTTP: 429 y 503 conservan su significado, 507 es falta de
	 * GPU y cualquier otro estado es una falla del procesamiento.
	 *
	 * @param estado          estado HTTP de la respuesta del servicio
	 * @param codigoServicio  campo {@code error} del cuerpo, o {@code null} si no se pudo leer
	 * @param detalleServicio campo {@code detalle} del cuerpo, o {@code null}
	 * @param gpuSolicitudId  identificador que el servicio asignó a la solicitud, o {@code null}
	 */
	static ErrorGpu traducir(int estado, String codigoServicio, String detalleServicio, String gpuSolicitudId) {
		HttpStatus http;
		String codigo;
		String detalle;
		String conocido = codigoServicio == null ? "" : codigoServicio;
		switch (conocido) {
			case "archivo_muy_grande", "lado_excedido", "pixeles_excedidos" -> {
				http = HttpStatus.CONTENT_TOO_LARGE;
				codigo = conocido;
				detalle = "La imagen supera los límites del servicio de filtros";
			}
			case "formato_no_admitido", "imagen_danada" -> {
				http = HttpStatus.UNSUPPORTED_MEDIA_TYPE;
				codigo = conocido;
				detalle = "El servicio de filtros no puede leer la imagen";
			}
			case "imagen_muy_pequena" -> {
				http = HttpStatus.UNPROCESSABLE_CONTENT;
				codigo = conocido;
				detalle = "La imagen es demasiado pequeña";
			}
			case "parametro_invalido" -> {
				http = HttpStatus.UNPROCESSABLE_CONTENT;
				codigo = conocido;
				detalle = "El servicio de filtros rechazó el filtro o sus parámetros";
			}
			case "cola_llena" -> {
				http = HttpStatus.TOO_MANY_REQUESTS;
				codigo = "cola_llena";
				detalle = "El servicio de filtros está saturado; puede reintentarse en unos segundos";
			}
			case "gpu_no_disponible", "memoria_gpu_insuficiente" -> {
				http = HttpStatus.SERVICE_UNAVAILABLE;
				codigo = "gpu_no_disponible";
				detalle = "El servicio de filtros no puede procesar la imagen en este momento";
			}
			case "resultado_no_encontrado", "error_cuda", "error_interno" -> {
				http = HttpStatus.BAD_GATEWAY;
				codigo = "error_procesamiento";
				detalle = "El servicio de filtros no pudo completar el procesamiento";
			}
			default -> {
				return porEstado(estado, codigoServicio, detalleServicio, gpuSolicitudId);
			}
		}
		return new ErrorGpu(http, codigo, detalle, codigoServicio, detalleServicio, gpuSolicitudId);
	}

	private static ErrorGpu porEstado(int estado, String codigoServicio, String detalleServicio,
			String gpuSolicitudId) {
		return switch (estado) {
			case 429 -> new ErrorGpu(HttpStatus.TOO_MANY_REQUESTS, "cola_llena",
					"El servicio de filtros está saturado; puede reintentarse en unos segundos", codigoServicio,
					detalleServicio, gpuSolicitudId);
			case 503, 507 -> new ErrorGpu(HttpStatus.SERVICE_UNAVAILABLE, "gpu_no_disponible",
					"El servicio de filtros no puede procesar la imagen en este momento", codigoServicio,
					detalleServicio, gpuSolicitudId);
			default -> new ErrorGpu(HttpStatus.BAD_GATEWAY, "error_procesamiento",
					"El servicio de filtros no pudo completar el procesamiento", codigoServicio, detalleServicio,
					gpuSolicitudId);
		};
	}

	/**
	 * Traduce una falla que no vino como respuesta del servicio: un tiempo agotado es 504, un
	 * servicio que no acepta la conexión o la corta es 503 y cualquier otra (una respuesta que no
	 * se puede leer) es una falla del procesamiento.
	 */
	private static Throwable traducirFalla(Throwable error) {
		if (error instanceof ErrorApi) {
			return error;
		}
		if (error instanceof TimeoutException) {
			return new ErrorGpu(HttpStatus.GATEWAY_TIMEOUT, "tiempo_agotado",
					"El servicio de filtros no respondió a tiempo", null, null);
		}
		if (error instanceof WebClientRequestException) {
			return new ErrorGpu(HttpStatus.SERVICE_UNAVAILABLE, "gpu_no_disponible",
					"El servicio de filtros no está disponible", null, null);
		}
		return erroneo("El servicio de filtros devolvió una respuesta que no se puede leer");
	}

	private static ErrorGpu erroneo(String detalle) {
		return new ErrorGpu(HttpStatus.BAD_GATEWAY, "error_procesamiento", detalle, null, null);
	}

	/** Registra la operación y el tipo de falla, sin cuerpos de respuesta ni contenido de imágenes. */
	private static void registrarFalla(String operacion, Throwable error) {
		registro.warn("GPU {} falló: {}", operacion, error instanceof ErrorGpu e
				? e.codigo() + (e.codigoServicio() == null ? "" : " (" + e.codigoServicio() + ")")
				: error.getClass().getSimpleName());
	}

	/** Cuerpo de error del servicio (servicio-gpu/api.md §2). */
	@JsonIgnoreProperties(ignoreUnknown = true)
	record ErrorServicio(String id, String error, String detalle) {
	}
}
