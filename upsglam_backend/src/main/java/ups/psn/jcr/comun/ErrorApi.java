package ups.psn.jcr.comun;

import java.util.Map;

import org.springframework.http.HttpStatus;

/**
 * Error de negocio con el código HTTP y el {@code codigo} estable que la aplicación usa para
 * decidir la alerta. {@link ManejadorErrores} lo convierte en una respuesta {@code ProblemDetail}.
 */
public class ErrorApi extends RuntimeException {

	private final HttpStatus estado;
	private final String codigo;
	private final String campo;

	public ErrorApi(HttpStatus estado, String codigo, String detalle) {
		this(estado, codigo, detalle, null);
	}

	public ErrorApi(HttpStatus estado, String codigo, String detalle, String campo) {
		super(detalle);
		this.estado = estado;
		this.codigo = codigo;
		this.campo = campo;
	}

	public HttpStatus estado() {
		return estado;
	}

	public String codigo() {
		return codigo;
	}

	/** Nombre del dato de la petición al que corresponde el error, o {@code null}. */
	public String campo() {
		return campo;
	}

	/**
	 * Campos adicionales del cuerpo de error, además de {@code codigo} y {@code campo}; por ejemplo,
	 * el {@code procesamientoId} de una solicitud que ya se registró en el historial.
	 */
	public Map<String, String> adicionales() {
		return Map.of();
	}
}
