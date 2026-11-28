package ups.psn.jcr.procesamientos;

import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

import org.springframework.r2dbc.core.DatabaseClient;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.ReactiveTransactionManager;
import org.springframework.transaction.reactive.TransactionalOperator;
import reactor.core.publisher.Mono;

/**
 * Consultas del historial de procesamientos. Toda modificación incluye al propietario en la
 * condición, de modo que un identificador ajeno nunca altera una fila.
 */
@Repository
public class ProcesamientosRepository {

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
}
