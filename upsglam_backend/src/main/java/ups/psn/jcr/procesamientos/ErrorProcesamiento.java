package ups.psn.jcr.procesamientos;

import java.util.Map;

import ups.psn.jcr.comun.ErrorApi;

/**
 * Error de una solicitud que ya se registró en el historial. Conserva el estado, el código y el
 * detalle del error original y agrega el {@code procesamientoId} al cuerpo de la respuesta, para
 * que la aplicación pueda localizar el intento fallido.
 */
public class ErrorProcesamiento extends ErrorApi {

	private final String procesamientoId;

	public ErrorProcesamiento(ErrorApi origen, String procesamientoId) {
		super(origen.estado(), origen.codigo(), origen.getMessage(), origen.campo());
		this.procesamientoId = procesamientoId;
	}

	public String procesamientoId() {
		return procesamientoId;
	}

	@Override
	public Map<String, String> adicionales() {
		return Map.of("procesamientoId", procesamientoId);
	}
}
