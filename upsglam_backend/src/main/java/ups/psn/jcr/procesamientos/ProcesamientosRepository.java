package ups.psn.jcr.procesamientos;

import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.UUID;
import java.util.function.Predicate;

import io.r2dbc.spi.Readable;
import org.springframework.r2dbc.core.DatabaseClient;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.ReactiveTransactionManager;
import org.springframework.transaction.reactive.TransactionalOperator;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.Cursor;

/**
 * Consultas del historial de procesamientos. Toda modificación incluye al propietario en la
 * condición, de modo que un identificador ajeno nunca altera una fila.
 */
@Repository
public class ProcesamientosRepository {

	/** Minutos tras los cuales una solicitud en {@code aplicando} se da por abandonada. */
	static final int VIGENCIA_EN_CURSO_MINUTOS = 5;

	private static final String COLUMNAS = """
			p.id, p.filtro, cast(p.parametros as text) as parametros, cast(p.estado as text) as estado,
			       p.original_clave, p.resultado_clave, p.error_codigo, p.creado,
			       (select pu.id from public.publicaciones pu where pu.procesamiento_id = p.id) as publicacion_id""";

	/** Las columnas de {@link FilaMetricas} que se leen junto con {@link #COLUMNAS}. */
	private static final String COLUMNAS_METRICAS = """
			p.gpu_solicitud_id, p.ancho, p.alto,
			       m.hilos_lanzados, m.ms_kernel, m.ms_cpu_gpu, m.ms_gpu_cpu, m.ms_total_servicio,
			       m.ms_total_api, cast(m.tiempos_servicio as text) as tiempos_servicio""";

	/** Consulta de los procesamientos de la foto del procesamiento {@code :id}, si es del usuario. */
	private static final String GRUPO_DE_UN_PROCESAMIENTO = """
			p.usuario_id = :usuario
			   and p.original_clave = (select o.original_clave from public.procesamientos o
			                            where o.id = :id and o.usuario_id = :usuario)""";

	private final DatabaseClient baseDeDatos;
	private final TransactionalOperator transaccion;

	public ProcesamientosRepository(DatabaseClient baseDeDatos, ReactiveTransactionManager gestor) {
		this.baseDeDatos = baseDeDatos;
		this.transaccion = TransactionalOperator.create(gestor);
	}

	/**
	 * Registra la solicitud en estado {@code aplicando}.
	 *
	 * @param parametros parámetros pedidos, en JSON
	 * @return la fecha de creación que asignó la base
	 */
	Mono<Instant> crear(UUID id, UUID usuario, String filtro, String parametros, String originalClave) {
		return baseDeDatos.sql("""
				insert into public.procesamientos (id, usuario_id, filtro, parametros, estado, original_clave)
				values (:id, :usuario, :filtro, cast(:parametros as jsonb), 'aplicando', :original)
				returning creado
				""")
				.bind("id", id)
				.bind("usuario", usuario)
				.bind("filtro", filtro)
				.bind("parametros", parametros)
				.bind("original", originalClave)
				.map(fila -> fila.get("creado", OffsetDateTime.class).toInstant())
				.one();
	}

	/**
	 * Registra un procesamiento nuevo sobre el original de otro procesamiento propio en {@code lista},
	 * o devuelve el que ya existe. Todo ocurre en una transacción con el grupo de filas que comparten
	 * ese original bloqueado, de modo que:
	 *
	 * <ul>
	 * <li>dos solicitudes idénticas simultáneas no crean dos filas: la segunda ve la fila en
	 * {@code aplicando} de la primera y responde {@link ReservaOriginal.EnCurso};</li>
	 * <li>un procesamiento no puede quedar apuntando a un original que otra solicitud eliminó:
	 * {@link #eliminar} toma el mismo bloqueo, así que o bien la fila nueva se registra antes y el
	 * original se conserva, o bien el original ya se eliminó y el origen deja de existir.</li>
	 * </ul>
	 *
	 * <p>Una fila en {@code aplicando} con más de {@value #VIGENCIA_EN_CURSO_MINUTOS} minutos se
	 * considera abandonada y no cuenta como solicitud en curso.
	 *
	 * @param origen          procesamiento propio, en {@code lista}, cuyo original se reutiliza
	 * @param parametros      parámetros pedidos, en JSON
	 * @param mismosParametros indica si una fila del mismo filtro tiene los mismos parámetros aplicados
	 * @return vacío si el origen no existe, es ajeno o no está en {@code lista}
	 */
	Mono<ReservaOriginal> reservarSobreOriginal(UUID id, UUID usuario, UUID origen, String filtro, String parametros,
			Predicate<FilaProcesamiento> mismosParametros) {
		return transaccion.transactional(claveDeOrigen(origen, usuario)
				.flatMap(clave -> bloquearGrupo(clave)
						.then(Mono.defer(() -> claveDeOrigen(origen, usuario)))
						.filter(clave::equals)
						.flatMap(confirmada -> equivalentes(usuario, clave, filtro)
								.filter(mismosParametros)
								.next()
								.<ReservaOriginal>map(fila -> "lista".equals(fila.estado()) ? new ReservaOriginal.Repetida(fila)
										: new ReservaOriginal.EnCurso(fila.id()))
								.switchIfEmpty(Mono.defer(() -> crearSobreOriginal(id, usuario, filtro, parametros, clave))))));
	}

	/** Clave del original de un procesamiento propio en {@code lista}; vacío si no existe o es ajeno. */
	private Mono<String> claveDeOrigen(UUID origen, UUID usuario) {
		return baseDeDatos.sql("""
				select original_clave from public.procesamientos
				 where id = :id and usuario_id = :usuario and estado = 'lista'
				""")
				.bind("id", origen)
				.bind("usuario", usuario)
				.map(fila -> fila.get("original_clave", String.class))
				.one();
	}

	/**
	 * Toma, hasta el final de la transacción, el bloqueo del grupo de procesamientos que comparten un
	 * original. Quien lo pide espera a que termine quien lo tiene, y sus consultas posteriores ven lo
	 * que aquel confirmó.
	 */
	private Mono<Void> bloquearGrupo(String originalClave) {
		return baseDeDatos.sql("""
				select 1 as bloqueado from (select pg_advisory_xact_lock(hashtextextended(:clave, 0))) b
				""")
				.bind("clave", originalClave)
				.map(fila -> 1)
				.one()
				.then();
	}

	/**
	 * Filas propias del grupo y del filtro que terminaron bien o siguen en curso, las terminadas
	 * primero.
	 */
	private Flux<FilaProcesamiento> equivalentes(UUID usuario, String originalClave, String filtro) {
		return baseDeDatos.sql("select " + COLUMNAS + """

				  from public.procesamientos p
				 where p.usuario_id = :usuario and p.original_clave = :clave and p.filtro = :filtro
				   and (p.estado = 'lista'
				        or (p.estado = 'aplicando' and p.creado > now() - make_interval(mins => :minutos)))
				 order by (p.estado = 'lista') desc, p.creado
				""")
				.bind("usuario", usuario)
				.bind("clave", originalClave)
				.bind("filtro", filtro)
				.bind("minutos", VIGENCIA_EN_CURSO_MINUTOS)
				.map(ProcesamientosRepository::aFila)
				.all();
	}

	private Mono<ReservaOriginal> crearSobreOriginal(UUID id, UUID usuario, String filtro, String parametros,
			String originalClave) {
		return crear(id, usuario, filtro, parametros, originalClave)
				.<ReservaOriginal>map(creado -> new ReservaOriginal.Nueva(originalClave, creado));
	}

	/**
	 * Guarda el resultado en una sola transacción: pasa el procesamiento a {@code lista}, inserta
	 * los kernels y, al final, las métricas con el tiempo total medido en ese momento. Si algún paso
	 * falla, no queda nada de los anteriores.
	 *
	 * @param inicioNanos instante de recepción de la imagen ({@link System#nanoTime()})
	 * @return {@code ms_total_api} guardado, en milisegundos
	 */
	Mono<Double> registrarExito(RegistroExito registro, long inicioNanos) {
		return transaccion.transactional(pasarALista(registro)
				.then(insertarKernels(registro))
				.then(Mono.defer(() -> {
					double msTotalApi = (System.nanoTime() - inicioNanos) / 1_000_000.0;
					return insertarMetricas(registro, msTotalApi).thenReturn(msTotalApi);
				})));
	}

	private Mono<Void> pasarALista(RegistroExito registro) {
		return baseDeDatos.sql("""
				update public.procesamientos
				   set estado = 'lista', gpu_solicitud_id = :gpu, parametros = cast(:parametros as jsonb),
				       ancho = :ancho, alto = :alto, resultado_clave = :resultado, terminado = now()
				 where id = :id and usuario_id = :usuario and estado = 'aplicando'
				""")
				.bind("gpu", registro.gpuSolicitudId())
				.bind("parametros", registro.parametros())
				.bind("ancho", registro.ancho())
				.bind("alto", registro.alto())
				.bind("resultado", registro.resultadoClave())
				.bind("id", registro.id())
				.bind("usuario", registro.usuario())
				.fetch().rowsUpdated()
				.flatMap(filas -> filas == 1 ? Mono.<Void>empty()
						: Mono.error(new IllegalStateException("El procesamiento ya no está en estado aplicando")));
	}

	private Mono<Void> insertarKernels(RegistroExito registro) {
		List<RegistroExito.Kernel> kernels = registro.kernels();
		StringBuilder filas = new StringBuilder();
		for (int i = 0; i < kernels.size(); i++) {
			filas.append(i == 0 ? "" : ", ").append("(:id, :orden").append(i).append(", :kernel").append(i)
					.append(", :bx").append(i).append(", :by").append(i).append(", :gx").append(i)
					.append(", :gy").append(i).append(", :hilos").append(i).append(", :ms").append(i).append(")");
		}
		DatabaseClient.GenericExecuteSpec consulta = baseDeDatos.sql("""
				insert into public.kernels_lanzados
				  (procesamiento_id, orden, kernel, bloque_x, bloque_y, grid_x, grid_y, hilos, ms)
				values\s""" + filas)
				.bind("id", registro.id());
		for (int i = 0; i < kernels.size(); i++) {
			RegistroExito.Kernel k = kernels.get(i);
			consulta = consulta
					.bind("orden" + i, (short) k.orden())
					.bind("kernel" + i, k.kernel())
					.bind("bx" + i, k.bloqueX())
					.bind("by" + i, k.bloqueY())
					.bind("gx" + i, k.gridX())
					.bind("gy" + i, k.gridY())
					.bind("hilos" + i, k.hilos())
					.bind("ms" + i, k.ms());
		}
		return consulta.fetch().rowsUpdated().then();
	}

	private Mono<Void> insertarMetricas(RegistroExito registro, double msTotalApi) {
		return baseDeDatos.sql("""
				insert into public.metricas_gpu
				  (procesamiento_id, hilos_lanzados, ms_kernel, ms_cpu_gpu, ms_gpu_cpu, ms_total_servicio,
				   ms_total_api, tiempos_servicio)
				values (:id, :hilos, :kernel, :cpuGpu, :gpuCpu, :servicio, :api, cast(:tiempos as jsonb))
				""")
				.bind("id", registro.id())
				.bind("hilos", registro.hilosLanzados())
				.bind("kernel", registro.msKernel())
				.bind("cpuGpu", registro.msCpuGpu())
				.bind("gpuCpu", registro.msGpuCpu())
				.bind("servicio", registro.msTotalServicio())
				.bind("api", msTotalApi)
				.bind("tiempos", registro.tiemposServicio())
				.fetch().rowsUpdated().then();
	}

	/**
	 * Pasa a {@code fallo} un procesamiento que sigue en {@code aplicando}. No toca uno ya terminado.
	 *
	 * @param gpuSolicitudId identificador del servicio de GPU si llegó a asignarse, o {@code null}
	 * @return las filas modificadas: 0 si ya no estaba en {@code aplicando}
	 */
	Mono<Long> marcarFallo(UUID id, UUID usuario, String gpuSolicitudId, String codigo, String detalle) {
		DatabaseClient.GenericExecuteSpec consulta = baseDeDatos.sql("""
				update public.procesamientos
				   set estado = 'fallo', error_codigo = :codigo, error_detalle = :detalle, terminado = now(),
				       gpu_solicitud_id = coalesce(:gpu, gpu_solicitud_id)
				 where id = :id and usuario_id = :usuario and estado = 'aplicando'
				""")
				.bind("codigo", codigo)
				.bind("detalle", detalle)
				.bind("id", id)
				.bind("usuario", usuario);
		consulta = gpuSolicitudId == null ? consulta.bindNull("gpu", String.class)
				: consulta.bind("gpu", gpuSolicitudId);
		return consulta.fetch().rowsUpdated();
	}

	// Lectura del historial ------------------------------------------------------------------

	/**
	 * Procesamientos del usuario, del más nuevo al más antiguo y con el id como desempate, a partir
	 * de la posición del cursor (exclusiva) si se indica.
	 *
	 * @param cantidad filas que se piden; quien llama pide una más que el límite para saber si quedan más
	 */
	Flux<FilaProcesamiento> listar(UUID usuario, Cursor cursor, int cantidad) {
		DatabaseClient.GenericExecuteSpec consulta;
		if (cursor == null) {
			consulta = baseDeDatos.sql("select " + COLUMNAS + """

					  from public.procesamientos p
					 where p.usuario_id = :usuario
					 order by p.creado desc, p.id desc
					 limit :cantidad
					""")
					.bind("usuario", usuario);
		}
		else {
			consulta = baseDeDatos.sql("select " + COLUMNAS + """

					  from public.procesamientos p
					 where p.usuario_id = :usuario
					   and (p.creado, p.id) < (cast(:fecha as timestamptz), cast(:id as uuid))
					 order by p.creado desc, p.id desc
					 limit :cantidad
					""")
					.bind("usuario", usuario)
					.bind("fecha", cursor.fecha().atOffset(ZoneOffset.UTC))
					.bind("id", cursor.id());
		}
		return consulta.bind("cantidad", cantidad).map(ProcesamientosRepository::aFila).all();
	}

	/** El procesamiento {@code id} si pertenece a {@code usuario}; vacío si no existe o es ajeno. */
	Mono<FilaProcesamiento> buscar(UUID id, UUID usuario) {
		return baseDeDatos.sql("select " + COLUMNAS + """

				  from public.procesamientos p
				 where p.id = :id and p.usuario_id = :usuario
				""")
				.bind("id", id)
				.bind("usuario", usuario)
				.map(ProcesamientosRepository::aFila)
				.one();
	}

	/**
	 * El procesamiento propio unido a sus métricas, que son {@code null} si no existen; vacío si el
	 * procesamiento no existe o es ajeno.
	 */
	Mono<FilaMetricas> buscarMetricas(UUID id, UUID usuario) {
		return baseDeDatos.sql("""
				select p.id, p.gpu_solicitud_id, p.filtro, cast(p.estado as text) as estado, p.ancho, p.alto,
				       m.hilos_lanzados, m.ms_kernel, m.ms_cpu_gpu, m.ms_gpu_cpu, m.ms_total_servicio,
				       m.ms_total_api, cast(m.tiempos_servicio as text) as tiempos_servicio
				  from public.procesamientos p
				  left join public.metricas_gpu m on m.procesamiento_id = p.id
				 where p.id = :id and p.usuario_id = :usuario
				""")
				.bind("id", id)
				.bind("usuario", usuario)
				.map(ProcesamientosRepository::aFilaMetricas)
				.one();
	}

	/** Kernels del procesamiento propio, en el orden en que se lanzaron. */
	Flux<FilaKernel> kernels(UUID id, UUID usuario) {
		return baseDeDatos.sql("""
				select k.orden, k.kernel, k.bloque_x, k.bloque_y, k.grid_x, k.grid_y, k.hilos, k.ms
				  from public.kernels_lanzados k
				  join public.procesamientos p on p.id = k.procesamiento_id
				 where p.id = :id and p.usuario_id = :usuario
				 order by k.orden
				""")
				.bind("id", id)
				.bind("usuario", usuario)
				.map(ProcesamientosRepository::aFilaKernel)
				.all();
	}

	/**
	 * Procesamientos del usuario agrupados por foto, la que comparten en {@code original_clave}. Las
	 * fotos van de la más reciente a la más antigua según su procesamiento más nuevo, con el id de
	 * ese procesamiento como desempate, a partir de la posición del cursor (exclusiva) si se indica.
	 * Cada foto llega completa: la página se recorta por fotos y nunca parte una. Dentro de cada foto
	 * los procesamientos van del más nuevo al más antiguo.
	 *
	 * @param cantidad fotos que se piden; quien llama pide una más que el límite para saber si quedan más
	 */
	Flux<FilaDeFoto> listarFotos(UUID usuario, Cursor cursor, int cantidad) {
		String desdeElCursor = cursor == null ? ""
				: " where (g.creado, g.id) < (cast(:fecha as timestamptz), cast(:cursorId as uuid))";
		DatabaseClient.GenericExecuteSpec consulta = baseDeDatos.sql("""
				with grupos as (
				  select distinct on (u.original_clave) u.original_clave, u.creado, u.id
				    from public.procesamientos u
				   where u.usuario_id = :usuario
				   order by u.original_clave, u.creado desc, u.id desc
				), pagina as (
				  select g.original_clave, g.creado, g.id from grupos g""" + desdeElCursor + """

				   order by g.creado desc, g.id desc
				   limit :cantidad
				)
				select\s""" + COLUMNAS + """
				, pagina.creado as grupo_creado, pagina.id as grupo_id
				  from pagina
				  join public.procesamientos p on p.usuario_id = :usuario and p.original_clave = pagina.original_clave
				 order by pagina.creado desc, pagina.id desc, p.creado desc, p.id desc
				""")
				.bind("usuario", usuario)
				.bind("cantidad", cantidad);
		if (cursor != null) {
			consulta = consulta
					.bind("fecha", cursor.fecha().atOffset(ZoneOffset.UTC))
					.bind("cursorId", cursor.id());
		}
		return consulta.map(fila -> new FilaDeFoto(aFila(fila), fila.get("grupo_creado", OffsetDateTime.class).toInstant(),
				fila.get("grupo_id", UUID.class))).all();
	}

	/**
	 * Todos los procesamientos de la foto del procesamiento {@code id}, con sus métricas, del más
	 * nuevo al más antiguo; vacío si el procesamiento no existe o es ajeno.
	 */
	Flux<FilaFicha> fichasDeFoto(UUID id, UUID usuario) {
		return baseDeDatos.sql("select " + COLUMNAS + ", " + COLUMNAS_METRICAS + """

				  from public.procesamientos p
				  left join public.metricas_gpu m on m.procesamiento_id = p.id
				 where\s""" + GRUPO_DE_UN_PROCESAMIENTO + """

				 order by p.creado desc, p.id desc
				""")
				.bind("id", id)
				.bind("usuario", usuario)
				.map(fila -> new FilaFicha(aFila(fila), aFilaMetricas(fila)))
				.all();
	}

	/** Kernels de todos los procesamientos de la foto del procesamiento {@code id}, por orden de lanzamiento. */
	Flux<FilaKernelDe> kernelsDeFoto(UUID id, UUID usuario) {
		return baseDeDatos.sql("""
				select k.procesamiento_id, k.orden, k.kernel, k.bloque_x, k.bloque_y, k.grid_x, k.grid_y, k.hilos, k.ms
				  from public.kernels_lanzados k
				  join public.procesamientos p on p.id = k.procesamiento_id
				 where\s""" + GRUPO_DE_UN_PROCESAMIENTO + """

				 order by k.procesamiento_id, k.orden
				""")
				.bind("id", id)
				.bind("usuario", usuario)
				.map(fila -> new FilaKernelDe(fila.get("procesamiento_id", UUID.class), aFilaKernel(fila)))
				.all();
	}

	/**
	 * Elimina el procesamiento propio que ya terminó, con sus métricas y kernels en cascada, y
	 * devuelve en la misma sentencia las claves de sus archivos, si estaba publicado y si otra fila
	 * sigue usando su original. La publicación conserva su imagen y pierde el enlace al
	 * procesamiento. Uno en {@code aplicando} no se elimina: la condición va en el propio
	 * {@code delete}, de modo que decidir y borrar son una sola operación, y la misma sentencia
	 * distingue ese caso de un procesamiento inexistente o ajeno.
	 *
	 * <p>Los procesamientos de una misma foto comparten el archivo original. La sentencia se ejecuta
	 * con el bloqueo del grupo de {@link #reservarSobreOriginal}: así, "ninguna otra fila lo usa"
	 * es una afirmación firme, porque una fila nueva sobre ese original o ya está confirmada y se
	 * ve, o espera a que esta transacción termine y entonces no encuentra el origen.
	 *
	 * @return las claves del procesamiento eliminado; {@link ArchivosEliminados#ocupado()} si estaba
	 *         en {@code aplicando}; vacío si no existe o es ajeno
	 */
	Mono<ArchivosEliminados> eliminar(UUID id, UUID usuario) {
		return transaccion.transactional(baseDeDatos.sql("""
				select original_clave from public.procesamientos where id = :id and usuario_id = :usuario
				""")
				.bind("id", id)
				.bind("usuario", usuario)
				.map(fila -> fila.get("original_clave", String.class))
				.one()
				.flatMap(clave -> bloquearGrupo(clave).then(Mono.defer(() -> eliminarFila(id, usuario)))));
	}

	private Mono<ArchivosEliminados> eliminarFila(UUID id, UUID usuario) {
		return baseDeDatos.sql("""
				with borrado as (
				  delete from public.procesamientos p
				   where p.id = :id and p.usuario_id = :usuario and p.estado <> 'aplicando'
				  returning p.original_clave, p.resultado_clave,
				            exists (select 1 from public.publicaciones pu where pu.procesamiento_id = p.id) as publicado,
				            exists (select 1 from public.procesamientos o
				                     where o.original_clave = p.original_clave and o.id <> p.id) as compartido
				)
				select b.original_clave, b.resultado_clave, b.publicado, b.compartido, false as en_curso from borrado b
				union all
				select null, null, false, false, true
				  from public.procesamientos p
				 where p.id = :id and p.usuario_id = :usuario and p.estado = 'aplicando'
				   and not exists (select 1 from borrado)
				""")
				.bind("id", id)
				.bind("usuario", usuario)
				.map(fila -> new ArchivosEliminados(fila.get("original_clave", String.class),
						fila.get("resultado_clave", String.class), Boolean.TRUE.equals(fila.get("publicado", Boolean.class)),
						Boolean.TRUE.equals(fila.get("en_curso", Boolean.class)),
						Boolean.TRUE.equals(fila.get("compartido", Boolean.class))))
				.one();
	}

	private static FilaProcesamiento aFila(Readable fila) {
		return new FilaProcesamiento(fila.get("id", UUID.class), fila.get("filtro", String.class),
				fila.get("parametros", String.class), fila.get("estado", String.class),
				fila.get("original_clave", String.class), fila.get("resultado_clave", String.class),
				fila.get("error_codigo", String.class), fila.get("creado", OffsetDateTime.class).toInstant(),
				fila.get("publicacion_id", UUID.class));
	}

	private static FilaMetricas aFilaMetricas(Readable fila) {
		return new FilaMetricas(fila.get("id", UUID.class), fila.get("gpu_solicitud_id", String.class),
				fila.get("filtro", String.class), fila.get("estado", String.class),
				fila.get("ancho", Integer.class), fila.get("alto", Integer.class),
				fila.get("hilos_lanzados", Long.class), fila.get("ms_kernel", Double.class),
				fila.get("ms_cpu_gpu", Double.class), fila.get("ms_gpu_cpu", Double.class),
				fila.get("ms_total_servicio", Double.class), fila.get("ms_total_api", Double.class),
				fila.get("tiempos_servicio", String.class));
	}

	private static FilaKernel aFilaKernel(Readable fila) {
		return new FilaKernel(fila.get("orden", Short.class), fila.get("kernel", String.class),
				fila.get("bloque_x", Integer.class), fila.get("bloque_y", Integer.class),
				fila.get("grid_x", Integer.class), fila.get("grid_y", Integer.class),
				fila.get("hilos", Long.class), fila.get("ms", Double.class));
	}
}
