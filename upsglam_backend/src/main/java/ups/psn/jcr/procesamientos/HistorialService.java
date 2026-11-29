package ups.psn.jcr.procesamientos;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import java.util.stream.Collectors;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;
import tools.jackson.core.type.TypeReference;
import tools.jackson.databind.json.JsonMapper;
import ups.psn.jcr.comun.Cursor;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.comun.Identificadores;
import ups.psn.jcr.comun.Pagina;
import ups.psn.jcr.comun.Paginacion;
import ups.psn.jcr.integracion.ClienteStorage;
import ups.psn.jcr.procesamientos.dto.FotoRespuesta;
import ups.psn.jcr.procesamientos.dto.KernelRespuesta;
import ups.psn.jcr.procesamientos.dto.MetricasProcesamientoRespuesta;
import ups.psn.jcr.procesamientos.dto.MetricasRespuesta;
import ups.psn.jcr.procesamientos.dto.ProcesamientoDeFotoRespuesta;
import ups.psn.jcr.procesamientos.dto.ProcesamientoRespuesta;

/**
 * Lectura y eliminación del historial de procesamientos de un usuario (api.md §6.3 a §6.5). Toda
 * consulta incluye al propietario, de modo que un procesamiento ajeno es indistinguible de uno
 * inexistente y responde 404.
 */
@Service
public class HistorialService {

	/** Elementos de una página del historial cuando la aplicación no indica el límite. */
	public static final int LIMITE_POR_DEFECTO = 15;

	/** Fotos por página de {@code GET /historial/fotos} cuando la aplicación no indica el límite. */
	public static final int LIMITE_FOTOS_POR_DEFECTO = 10;

	/** Firmas de URL simultáneas dentro de una misma página, para no saturar a Storage. */
	private static final int FIRMAS_SIMULTANEAS = 8;

	private static final String ESTADO_FALLO = "fallo";
	private static final TypeReference<Map<String, Object>> OBJETO = new TypeReference<>() {
	};
	private static final Logger registro = LoggerFactory.getLogger(HistorialService.class);

	private final ProcesamientosRepository repositorio;
	private final ClienteStorage storage;
	private final JsonMapper json;

	public HistorialService(ProcesamientosRepository repositorio, ClienteStorage storage, JsonMapper json) {
		this.repositorio = repositorio;
		this.storage = storage;
		this.json = json;
	}

	/**
	 * Una página del historial del usuario, del más nuevo al más antiguo.
	 *
	 * @param limite texto del parámetro {@code limite}, o {@code null}
	 * @param cursor texto del parámetro {@code cursor}, o {@code null} para la primera página
	 * @throws ErrorApi 422 {@code campo_invalido} si el límite o el cursor no son válidos
	 */
	public Mono<Pagina<ProcesamientoRespuesta>> historial(UUID actor, String limite, String cursor) {
		return Mono.defer(() -> {
			int cantidad = Paginacion.limite(limite, LIMITE_POR_DEFECTO);
			Cursor posicion = Paginacion.cursor(cursor);
			// Se pide una fila más que el límite para saber si quedan más sin una segunda consulta.
			return repositorio.listar(actor, posicion, cantidad + 1)
					.collectList()
					.flatMap(filas -> {
						Pagina<FilaProcesamiento> pagina = Pagina.de(filas, cantidad,
								fila -> new Cursor(fila.creado(), fila.id()));
						return Flux.fromIterable(pagina.elementos())
								.flatMapSequential(this::aRespuesta, FIRMAS_SIMULTANEAS)
								.collectList()
								.map(elementos -> new Pagina<>(elementos, pagina.siguienteCursor(), pagina.hayMas()));
					});
		});
	}

	/**
	 * Una página del historial agrupado por foto: cada foto con todos sus procesamientos, de la que
	 * tiene el procesamiento más reciente a la más antigua. La página se recorta por fotos, de modo
	 * que ninguna se reparte entre dos páginas ni se repite.
	 *
	 * @param limite texto del parámetro {@code limite}, o {@code null}
	 * @param cursor texto del parámetro {@code cursor}, o {@code null} para la primera página
	 * @throws ErrorApi 422 {@code campo_invalido} si el límite o el cursor no son válidos
	 */
	public Mono<Pagina<FotoRespuesta>> fotos(UUID actor, String limite, String cursor) {
		return Mono.defer(() -> {
			int cantidad = Paginacion.limite(limite, LIMITE_FOTOS_POR_DEFECTO);
			Cursor posicion = Paginacion.cursor(cursor);
			// Se piden las fotos de una más que el límite para saber si quedan más sin otra consulta.
			return repositorio.listarFotos(actor, posicion, cantidad + 1)
					.collectList()
					.flatMap(filas -> {
						Pagina<GrupoDeFoto> pagina = Pagina.de(agrupar(filas), cantidad,
								grupo -> new Cursor(grupo.creado(), grupo.id()));
						return aFotos(pagina.elementos(), Map.of())
								.map(fotos -> new Pagina<>(fotos, pagina.siguienteCursor(), pagina.hayMas()));
					});
		});
	}

	/**
	 * La foto de un procesamiento del usuario con todos sus procesamientos y la ficha técnica de GPU
	 * de cada uno, de modo que no hacen falta consultas por filtro.
	 *
	 * @throws ErrorApi 404 {@code no_encontrado} si el procesamiento no existe o es ajeno
	 */
	public Mono<FotoRespuesta> foto(UUID actor, String id) {
		return Mono.defer(() -> {
			UUID procesamiento = Identificadores.recurso(id);
			return repositorio.fichasDeFoto(procesamiento, actor)
					.collectList()
					.filter(fichas -> !fichas.isEmpty())
					.switchIfEmpty(Mono.error(this::noEncontrado))
					.flatMap(fichas -> repositorio.kernelsDeFoto(procesamiento, actor)
							.collectList()
							.flatMap(kernels -> {
								Map<UUID, List<KernelRespuesta>> porProcesamiento = kernels.stream()
										.collect(Collectors.groupingBy(FilaKernelDe::procesamiento, LinkedHashMap::new,
												Collectors.mapping(k -> aKernel(k.kernel()), Collectors.toList())));
								Map<UUID, MetricasProcesamientoRespuesta> metricas = new LinkedHashMap<>();
								fichas.forEach(ficha -> metricas.put(ficha.fila().id(), aMetricasDeFoto(ficha.metricas(),
										porProcesamiento.getOrDefault(ficha.fila().id(), List.of()))));
								GrupoDeFoto grupo = new GrupoDeFoto(fichas.get(0).fila().originalClave(),
										fichas.get(0).fila().creado(), fichas.get(0).fila().id(),
										fichas.stream().map(FilaFicha::fila).toList());
								return aFotos(List.of(grupo), metricas).map(fotos -> fotos.get(0));
							}));
		});
	}

	/** Un procesamiento del usuario. */
	public Mono<ProcesamientoRespuesta> detalle(UUID actor, String id) {
		return Mono.defer(() -> repositorio.buscar(Identificadores.recurso(id), actor)
				.switchIfEmpty(Mono.error(this::noEncontrado))
				.flatMap(this::aRespuesta));
	}

	/** Métricas de GPU de un procesamiento del usuario, con sus kernels en el orden de lanzamiento. */
	public Mono<MetricasRespuesta> metricas(UUID actor, String id) {
		return Mono.defer(() -> {
			UUID procesamiento = Identificadores.recurso(id);
			return repositorio.buscarMetricas(procesamiento, actor)
					.switchIfEmpty(Mono.error(this::noEncontrado))
					.flatMap(fila -> repositorio.kernels(procesamiento, actor)
							.map(HistorialService::aKernel)
							.collectList()
							.map(kernels -> aMetricas(fila, kernels)));
		});
	}

	/**
	 * Elimina un procesamiento del usuario y sus archivos: el original, salvo que otra fila lo siga
	 * usando, y, si no está publicado, el resultado. Si está publicado, el resultado se conserva
	 * porque es la imagen de la publicación. Los procesamientos de una misma foto comparten el
	 * original, de modo que se elimina con el último que lo usa.
	 *
	 * <p>Un procesamiento en {@code aplicando} no se elimina: sigue en curso y su solicitud aún
	 * escribe en Storage y en la base, por lo que responde 409 {@code procesamiento_en_curso} sin
	 * cambiar nada.
	 *
	 * <p>La fila se elimina primero y devuelve si estaba publicado, de modo que esa decisión y la
	 * eliminación son una sola operación. Si Storage falla después, el procesamiento ya no existe y
	 * los archivos quedan sin referencia; se registra una advertencia con sus claves y la respuesta
	 * sigue siendo 204. La operación continúa aunque la aplicación cierre la conexión.
	 */
	public Mono<Void> eliminar(UUID actor, String id) {
		return Mono.defer(() -> {
			UUID procesamiento = Identificadores.recurso(id);
			return protegido(repositorio.eliminar(procesamiento, actor)
					.switchIfEmpty(Mono.error(this::noEncontrado))
					.flatMap(archivos -> archivos.enCurso() ? Mono.<Void>error(enCurso()) : eliminarArchivos(archivos)));
		});
	}

	private static <T> Mono<T> protegido(Mono<T> operacion) {
		return ProcesamientosService.protegido(operacion);
	}

	private Mono<Void> eliminarArchivos(ArchivosEliminados archivos) {
		List<String> claves = new ArrayList<>();
		if (!archivos.originalCompartido()) {
			claves.add(archivos.originalClave());
		}
		if (archivos.resultadoClave() != null && !archivos.publicado()) {
			claves.add(archivos.resultadoClave());
		}
		return Flux.fromIterable(claves)
				.concatMap(clave -> eliminarArchivo(clave))
				.then();
	}

	/** Elimina un archivo dado por su clave {@code bucket/ruta}; una falla se registra y no se propaga. */
	private Mono<Void> eliminarArchivo(String clave) {
		int corte = clave.indexOf('/');
		if (corte < 1) {
			registro.warn("Clave de archivo con formato inesperado: {}", clave);
			return Mono.empty();
		}
		return storage.eliminar(clave.substring(0, corte), List.of(clave.substring(corte + 1)))
				.onErrorResume(error -> {
					registro.warn("No se pudo eliminar el archivo {} de un procesamiento eliminado", clave);
					return Mono.empty();
				});
	}

	// Fotos --------------------------------------------------------------------------------------

	/** Procesamientos de una foto, con la posición de la foto en la lista. */
	private record GrupoDeFoto(String originalClave, Instant creado, UUID id, List<FilaProcesamiento> filas) {
	}

	/** Archivo que se firma; {@code tolerante} deja la URL en {@code null} si Storage falla. */
	private record Firma(String bucket, String clave, boolean tolerante) {
	}

	/** Reúne las filas de cada foto, conservando el orden en que llegan. */
	private static List<GrupoDeFoto> agrupar(List<FilaDeFoto> filas) {
		Map<String, List<FilaProcesamiento>> porFoto = new LinkedHashMap<>();
		Map<String, FilaDeFoto> posiciones = new LinkedHashMap<>();
		for (FilaDeFoto fila : filas) {
			String clave = fila.fila().originalClave();
			porFoto.computeIfAbsent(clave, k -> new ArrayList<>()).add(fila.fila());
			posiciones.putIfAbsent(clave, fila);
		}
		List<GrupoDeFoto> grupos = new ArrayList<>();
		porFoto.forEach((clave, procesamientos) -> {
			FilaDeFoto posicion = posiciones.get(clave);
			grupos.add(new GrupoDeFoto(clave, posicion.grupoCreado(), posicion.grupoId(), procesamientos));
		});
		return grupos;
	}

	/**
	 * Arma las fotos y firma de una vez todos los archivos de la página, con pocas firmas
	 * simultáneas. El original de una foto sin ningún procesamiento en {@code lista} puede no haberse
	 * subido: su URL queda en {@code null} en lugar de hacer fallar la página.
	 *
	 * @param metricas ficha de cada procesamiento por su id; vacío si la respuesta no la incluye
	 */
	private Mono<List<FotoRespuesta>> aFotos(List<GrupoDeFoto> grupos, Map<UUID, MetricasProcesamientoRespuesta> metricas) {
		Map<String, Firma> firmas = new LinkedHashMap<>();
		for (GrupoDeFoto grupo : grupos) {
			boolean conResultado = grupo.filas().stream()
					.anyMatch(fila -> ProcesamientosService.ESTADO_LISTA.equals(fila.estado()));
			firmas.put(grupo.originalClave(),
					new Firma(ProcesamientosService.BUCKET_ORIGINALES, grupo.originalClave(), !conResultado));
			grupo.filas().stream()
					.filter(fila -> ProcesamientosService.ESTADO_LISTA.equals(fila.estado()))
					.forEach(fila -> firmas.put(fila.resultadoClave(),
							new Firma(ProcesamientosService.BUCKET_RESULTADOS, fila.resultadoClave(), false)));
		}
		return Flux.fromIterable(firmas.values())
				.flatMap(firma -> firmar(firma.bucket(), firma.clave(), firma.tolerante())
						.map(url -> Map.entry(firma.clave(), url)), FIRMAS_SIMULTANEAS)
				.collectMap(Map.Entry::getKey, Map.Entry::getValue)
				.map(urls -> grupos.stream()
						.map(grupo -> new FotoRespuesta(grupo.originalClave(), urls.get(grupo.originalClave()).orElse(null),
								grupo.creado().truncatedTo(ChronoUnit.SECONDS),
								grupo.filas().stream()
										.map(fila -> aProcesamientoDeFoto(fila, urls, metricas.get(fila.id())))
										.toList()))
						.toList());
	}

	private ProcesamientoDeFotoRespuesta aProcesamientoDeFoto(FilaProcesamiento fila,
			Map<String, Optional<String>> urls, MetricasProcesamientoRespuesta metricas) {
		boolean lista = ProcesamientosService.ESTADO_LISTA.equals(fila.estado());
		return new ProcesamientoDeFotoRespuesta(fila.id().toString(), fila.filtro(), objeto(fila.parametros()),
				fila.estado(), lista ? urls.get(fila.resultadoClave()).orElse(null) : null,
				lista ? fila.resultadoClave() : null, idPublicacion(fila), fila.creado().truncatedTo(ChronoUnit.SECONDS),
				ESTADO_FALLO.equals(fila.estado()) ? fila.errorCodigo() : null, metricas);
	}

	private static String idPublicacion(FilaProcesamiento fila) {
		return fila.publicacionId() == null ? null : fila.publicacionId().toString();
	}

	// Respuestas ---------------------------------------------------------------------------------

	/**
	 * Firma las URL del procesamiento. Solo uno en estado {@code lista} garantiza sus dos archivos: si
	 * no lo está, el original puede no haberse subido, y entonces su URL es {@code null} en lugar de
	 * hacer fallar la lista completa.
	 */
	Mono<ProcesamientoRespuesta> aRespuesta(FilaProcesamiento fila) {
		boolean lista = ProcesamientosService.ESTADO_LISTA.equals(fila.estado());
		Mono<Optional<String>> original = firmar(ProcesamientosService.BUCKET_ORIGINALES, fila.originalClave(), !lista);
		Mono<Optional<String>> resultado = lista
				? firmar(ProcesamientosService.BUCKET_RESULTADOS, fila.resultadoClave(), false)
				: Mono.just(Optional.empty());
		return Mono.zip(original, resultado)
				.map(urls -> new ProcesamientoRespuesta(fila.id().toString(), fila.filtro(), objeto(fila.parametros()),
						fila.estado(), urls.getT1().orElse(null), fila.originalClave(),
						urls.getT2().orElse(null), lista ? fila.resultadoClave() : null,
						fila.creado().truncatedTo(ChronoUnit.SECONDS), idPublicacion(fila),
						ESTADO_FALLO.equals(fila.estado()) ? fila.errorCodigo() : null));
	}

	/** URL firmada del archivo; si {@code tolerante}, una falla de Storage deja la URL en {@code null}. */
	private Mono<Optional<String>> firmar(String bucket, String clave, boolean tolerante) {
		Mono<Optional<String>> firma = storage.firmarUrl(bucket, rutaDe(clave)).map(Optional::of);
		return tolerante ? firma.onErrorReturn(Optional.empty()) : firma;
	}

	private static String rutaDe(String clave) {
		return clave.substring(clave.indexOf('/') + 1);
	}

	private Map<String, Object> objeto(String texto) {
		if (texto == null || texto.isBlank()) {
			return new LinkedHashMap<>();
		}
		return json.readValue(texto, OBJETO);
	}

	private static KernelRespuesta aKernel(FilaKernel fila) {
		return new KernelRespuesta(fila.orden(), fila.kernel(), List.of(fila.bloqueX(), fila.bloqueY()),
				List.of(fila.gridX(), fila.gridY()), fila.hilos(), fila.ms());
	}

	private MetricasRespuesta aMetricas(FilaMetricas fila, List<KernelRespuesta> kernels) {
		return new MetricasRespuesta(fila.id().toString(), fila.gpuSolicitudId(), fila.filtro(), fila.estado(),
				fila.ancho(), fila.alto(), fila.hilosLanzados(), fila.msKernel(), fila.msCpuGpu(), fila.msGpuCpu(),
				fila.msTotalServicio(), fila.msTotalApi(),
				fila.tiemposServicio() == null ? null : objeto(fila.tiemposServicio()), kernels);
	}

	private MetricasProcesamientoRespuesta aMetricasDeFoto(FilaMetricas fila, List<KernelRespuesta> kernels) {
		return new MetricasProcesamientoRespuesta(fila.gpuSolicitudId(), fila.ancho(), fila.alto(),
				fila.hilosLanzados(), fila.msKernel(), fila.msCpuGpu(), fila.msGpuCpu(), fila.msTotalServicio(),
				fila.msTotalApi(), fila.tiemposServicio() == null ? null : objeto(fila.tiemposServicio()), kernels);
	}

	private ErrorApi enCurso() {
		return new ErrorApi(HttpStatus.CONFLICT, "procesamiento_en_curso",
				"El procesamiento sigue en curso; puede eliminarse cuando termine");
	}

	private ErrorApi noEncontrado() {
		return new ErrorApi(HttpStatus.NOT_FOUND, "no_encontrado", "El procesamiento no existe");
	}
}
