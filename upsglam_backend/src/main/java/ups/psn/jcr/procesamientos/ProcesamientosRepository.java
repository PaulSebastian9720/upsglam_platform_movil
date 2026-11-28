package ups.psn.jcr.procesamientos;

import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.UUID;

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

	private static final String COLUMNAS = """
			p.id, p.filtro, cast(p.parametros as text) as parametros, cast(p.estado as text) as estado,
			       p.original_clave, p.resultado_clave, p.error_codigo, p.creado""";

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
				.map(fila -> new FilaMetricas(fila.get("id", UUID.class), fila.get("gpu_solicitud_id", String.class),
						fila.get("filtro", String.class), fila.get("estado", String.class),
						fila.get("ancho", Integer.class), fila.get("alto", Integer.class),
						fila.get("hilos_lanzados", Long.class), fila.get("ms_kernel", Double.class),
						fila.get("ms_cpu_gpu", Double.class), fila.get("ms_gpu_cpu", Double.class),
						fila.get("ms_total_servicio", Double.class), fila.get("ms_total_api", Double.class),
						fila.get("tiempos_servicio", String.class)))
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
				.map(fila -> new FilaKernel(fila.get("orden", Short.class), fila.get("kernel", String.class),
						fila.get("bloque_x", Integer.class), fila.get("bloque_y", Integer.class),
						fila.get("grid_x", Integer.class), fila.get("grid_y", Integer.class),
						fila.get("hilos", Long.class), fila.get("ms", Double.class)))
				.all();
	}

	/**
	 * Elimina el procesamiento propio que ya terminó, con sus métricas y kernels en cascada, y
	 * devuelve en la misma sentencia las claves de sus archivos y si estaba publicado. La
	 * publicación conserva su imagen y pierde el enlace al procesamiento. Uno en {@code aplicando}
	 * no se elimina: la condición va en el propio {@code delete}, de modo que decidir y borrar son
	 * una sola operación, y la misma sentencia distingue ese caso de un procesamiento inexistente o
	 * ajeno.
	 *
	 * @return las claves del procesamiento eliminado; {@link ArchivosEliminados#ocupado()} si estaba
	 *         en {@code aplicando}; vacío si no existe o es ajeno
	 */
	Mono<ArchivosEliminados> eliminar(UUID id, UUID usuario) {
		return baseDeDatos.sql("""
				with borrado as (
				  delete from public.procesamientos p
				   where p.id = :id and p.usuario_id = :usuario and p.estado <> 'aplicando'
				  returning p.original_clave, p.resultado_clave,
				            exists (select 1 from public.publicaciones pu where pu.procesamiento_id = p.id) as publicado
				)
				select b.original_clave, b.resultado_clave, b.publicado, false as en_curso from borrado b
				union all
				select null, null, false, true
				  from public.procesamientos p
				 where p.id = :id and p.usuario_id = :usuario and p.estado = 'aplicando'
				   and not exists (select 1 from borrado)
				""")
				.bind("id", id)
				.bind("usuario", usuario)
				.map(fila -> new ArchivosEliminados(fila.get("original_clave", String.class),
						fila.get("resultado_clave", String.class), Boolean.TRUE.equals(fila.get("publicado", Boolean.class)),
						Boolean.TRUE.equals(fila.get("en_curso", Boolean.class))))
				.one();
	}

	private static FilaProcesamiento aFila(Readable fila) {
		return new FilaProcesamiento(fila.get("id", UUID.class), fila.get("filtro", String.class),
				fila.get("parametros", String.class), fila.get("estado", String.class),
				fila.get("original_clave", String.class), fila.get("resultado_clave", String.class),
				fila.get("error_codigo", String.class), fila.get("creado", OffsetDateTime.class).toInstant());
	}
}
