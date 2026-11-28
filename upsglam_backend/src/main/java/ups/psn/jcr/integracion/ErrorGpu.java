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

	/**
	 * @param codigoServicio  código {@code error} del cuerpo del servicio, o {@code null} si la falla
	 *                        no vino de una respuesta del servicio (conexión rechazada, tiempo agotado)
	 * @param detalleServicio texto {@code detalle} del servicio, o {@code null}
	 */
	public ErrorGpu(HttpStatus estado, String codigo, String detalle, String codigoServicio, String detalleServicio) {
		super(estado, codigo, detalle);
		this.codigoServicio = codigoServicio;
		this.detalleServicio = detalleServicio;
	}

	/** Código de error del servicio ({@code cola_llena}, {@code memoria_gpu_insuficiente}…), o {@code null}. */
	public String codigoServicio() {
		return codigoServicio;
	}

	/** Detalle que informó el servicio, o {@code null}. */
	public String detalleServicio() {
		return detalleServicio;
	}
}
