package ups.psn.jcr.comun;

import java.util.List;
import java.util.Map;

import jakarta.validation.ConstraintViolation;
import jakarta.validation.ConstraintViolationException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.annotation.Order;
import org.springframework.core.io.buffer.DataBufferLimitException;
import org.springframework.http.HttpStatus;
import org.springframework.http.HttpStatusCode;
import org.springframework.stereotype.Component;
import org.springframework.validation.FieldError;
import org.springframework.validation.method.ParameterValidationResult;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.web.server.ServerWebExchange;
import org.springframework.web.server.ServerWebInputException;
import org.springframework.web.server.WebExceptionHandler;
import org.springframework.web.bind.support.WebExchangeBindException;
import org.springframework.web.method.annotation.HandlerMethodValidationException;
import reactor.core.publisher.Mono;

/**
 * Convierte cualquier excepción en una respuesta {@code ProblemDetail} con un {@code codigo}
 * estable. La validación produce 400 {@code cuerpo_invalido} o 422 {@code campo_invalido}; las
 * fallas inesperadas producen 500 {@code error_interno} sin ningún detalle interno, que solo se
 * registra en el servidor.
 */
@Component
@Order(-2)
public class ManejadorErrores implements WebExceptionHandler {

	private static final Logger registro = LoggerFactory.getLogger(ManejadorErrores.class);

	private final EscritorProblemas escritor;

	public ManejadorErrores(EscritorProblemas escritor) {
		this.escritor = escritor;
	}

	@Override
	public Mono<Void> handle(ServerWebExchange intercambio, Throwable error) {
		if (intercambio.getResponse().isCommitted()) {
			return Mono.error(error);
		}
		Problema p = traducir(error);
		if (p.estado().is5xxServerError() && error instanceof ErrorApi) {
			// Falla prevista (GPU caída, Storage, tiempo agotado): se anota sin traza de pila.
			registro.warn("Falla {} ({}) en {} {}", p.estado().value(), p.codigo(), intercambio.getRequest().getMethod(),
					intercambio.getRequest().getPath().value());
		} else if (p.estado().is5xxServerError()) {
			registro.error("Falla {} en {} {}", p.estado().value(), intercambio.getRequest().getMethod(),
					intercambio.getRequest().getPath().value(), error);
		}
		return escritor.escribir(intercambio, p.estado(), p.codigo(), p.detalle(), p.campo(), p.adicionales());
	}

	private Problema traducir(Throwable error) {
		if (error instanceof ErrorApi e) {
			return new Problema(e.estado(), e.codigo(), e.getMessage(), e.campo(), e.adicionales());
		}
		if (error instanceof WebExchangeBindException e) {
			FieldError primero = e.getFieldErrors().isEmpty() ? null : e.getFieldErrors().get(0);
			return primero == null
					? new Problema(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "Un dato no es válido", null)
					: new Problema(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", mensaje(primero.getDefaultMessage()),
							primero.getField());
		}
		if (error instanceof HandlerMethodValidationException e) {
			List<ParameterValidationResult> resultados = e.getParameterValidationResults();
			ParameterValidationResult primero = resultados.isEmpty() ? null : resultados.get(0);
			String campo = primero == null ? null : primero.getMethodParameter().getParameterName();
			String detalle = primero == null || primero.getResolvableErrors().isEmpty() ? null
					: primero.getResolvableErrors().get(0).getDefaultMessage();
			return new Problema(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", mensaje(detalle), campo);
		}
		if (error instanceof ConstraintViolationException e) {
			ConstraintViolation<?> primera = e.getConstraintViolations().stream().findFirst().orElse(null);
			String campo = null;
			if (primera != null) {
				for (var nodo : primera.getPropertyPath()) {
					campo = nodo.getName();
				}
			}
			return new Problema(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido",
					mensaje(primera == null ? null : primera.getMessage()), campo);
		}
		if (error instanceof DataBufferLimitException) {
			return new Problema(HttpStatus.CONTENT_TOO_LARGE, "archivo_muy_grande", "El archivo supera el tamaño permitido",
					null);
		}
		if (error instanceof ServerWebInputException) {
			return new Problema(HttpStatus.BAD_REQUEST, "cuerpo_invalido", "La petición está mal formada", null);
		}
		if (error instanceof ResponseStatusException e) {
			return porEstado(e.getStatusCode());
		}
		return new Problema(HttpStatus.INTERNAL_SERVER_ERROR, "error_interno", "Ocurrió un error inesperado", null);
	}

	private Problema porEstado(HttpStatusCode codigoHttp) {
		HttpStatus estado = HttpStatus.resolve(codigoHttp.value());
		if (estado == null || estado.is5xxServerError()) {
			return new Problema(HttpStatus.INTERNAL_SERVER_ERROR, "error_interno", "Ocurrió un error inesperado", null);
		}
		return switch (estado) {
			case BAD_REQUEST -> new Problema(estado, "cuerpo_invalido", "La petición está mal formada", null);
			case UNAUTHORIZED -> new Problema(estado, "no_autenticado", "Se requiere un token válido", null);
			case FORBIDDEN -> new Problema(estado, "prohibido", "La operación no está permitida", null);
			case NOT_FOUND -> new Problema(estado, "no_encontrado", "El recurso no existe", null);
			case METHOD_NOT_ALLOWED -> new Problema(estado, "metodo_no_permitido", "El método no está permitido en esta ruta",
					null);
			case NOT_ACCEPTABLE -> new Problema(estado, "no_aceptable", "No se puede responder en el formato pedido", null);
			case CONTENT_TOO_LARGE -> new Problema(estado, "archivo_muy_grande", "El archivo supera el tamaño permitido",
					null);
			case UNSUPPORTED_MEDIA_TYPE -> new Problema(estado, "formato_no_admitido", "El formato no es admitido", null);
			default -> new Problema(estado, "solicitud_invalida", "La petición no puede procesarse", null);
		};
	}

	private static String mensaje(String detalle) {
		return detalle == null || detalle.isBlank() ? "Un dato no es válido" : detalle;
	}

	private record Problema(HttpStatus estado, String codigo, String detalle, String campo,
			Map<String, String> adicionales) {

		Problema(HttpStatus estado, String codigo, String detalle, String campo) {
			this(estado, codigo, detalle, campo, Map.of());
		}
	}
}
