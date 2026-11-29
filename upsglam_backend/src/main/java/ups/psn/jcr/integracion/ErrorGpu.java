package ups.psn.jcr.integracion;

import org.springframework.http.HttpStatus;
import ups.psn.jcr.comun.ErrorApi;

/**
 * Falla del servicio de GPU ya traducida al error que se responde a la aplicación
 * ({@link #estado()} y {@link #codigo()}). Conserva además lo que informó el servicio, para
 * registrarlo en el historial.
 */
public class ErrorGpu extends ErrorApi {

	private final String codigoServicio;
	private final String detalleServicio;
	private final String gpuSolicitudId;

	/**
	 * @param codigoServicio  código {@code error} del cuerpo del servicio, o {@code null} si la falla
	 *                        no vino de una respuesta del servicio (conexión rechazada, tiempo agotado)
	 * @param detalleServicio texto {@code detalle} del servicio, o {@code null}
	 */
	public ErrorGpu(HttpStatus estado, String codigo, String detalle, String codigoServicio, String detalleServicio) {
		this(estado, codigo, detalle, codigoServicio, detalleServicio, null);
	}

	/**
	 * @param gpuSolicitudId identificador que el servicio asignó a la solicitud fallida
	 *                       ({@code X-Request-Id} o {@code id} del cuerpo), o {@code null} si no hubo
	 *                       respuesta del servicio
	 */
	public ErrorGpu(HttpStatus estado, String codigo, String detalle, String codigoServicio, String detalleServicio,
			String gpuSolicitudId) {
		super(estado, codigo, detalle);
		this.codigoServicio = codigoServicio;
		this.detalleServicio = detalleServicio;
		this.gpuSolicitudId = gpuSolicitudId;
	}

	/** Código de error del servicio ({@code cola_llena}, {@code memoria_gpu_insuficiente}…), o {@code null}. */
	public String codigoServicio() {
		return codigoServicio;
	}

	/** Detalle que informó el servicio, o {@code null}. */
	public String detalleServicio() {
		return detalleServicio;
	}

	/**
	 * Identificador que el servicio de GPU asignó a la solicitud que falló, el mismo que figura en
	 * sus registros, o {@code null} si el servicio no llegó a responder.
	 */
	public String gpuSolicitudId() {
		return gpuSolicitudId;
	}
}
