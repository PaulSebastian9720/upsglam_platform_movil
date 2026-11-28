package ups.psn.jcr.comun;

import java.util.LinkedHashMap;
import java.util.Map;

import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.server.reactive.ServerHttpResponse;
import org.springframework.stereotype.Component;
import org.springframework.web.server.ServerWebExchange;
import reactor.core.publisher.Mono;
import tools.jackson.databind.json.JsonMapper;

/**
 * Escribe respuestas {@code application/problem+json} (RFC 9457) con el campo adicional
 * {@code codigo}. Lo usan el manejador global de errores y los manejadores de seguridad, que
 * actúan antes de llegar a un controlador.
 */
@Component
public class EscritorProblemas {

	public static final MediaType PROBLEM_JSON = MediaType.APPLICATION_PROBLEM_JSON;

	private final JsonMapper jsonMapper;

	public EscritorProblemas(JsonMapper jsonMapper) {
		this.jsonMapper = jsonMapper;
	}

	public Mono<Void> escribir(ServerWebExchange intercambio, HttpStatus estado, String codigo, String detalle) {
		return escribir(intercambio, estado, codigo, detalle, null);
	}

	public Mono<Void> escribir(ServerWebExchange intercambio, HttpStatus estado, String codigo, String detalle,
			String campo) {
		return escribir(intercambio, estado, codigo, detalle, campo, Map.of());
	}

	/** Igual que la anterior, con campos adicionales después de {@code campo}. */
	public Mono<Void> escribir(ServerWebExchange intercambio, HttpStatus estado, String codigo, String detalle,
			String campo, Map<String, String> adicionales) {
		ServerHttpResponse respuesta = intercambio.getResponse();
		if (respuesta.isCommitted()) {
			return Mono.empty();
		}
		Map<String, Object> cuerpo = new LinkedHashMap<>();
		cuerpo.put("type", "about:blank");
		cuerpo.put("title", estado.getReasonPhrase());
		cuerpo.put("status", estado.value());
		cuerpo.put("detail", detalle);
		cuerpo.put("instance", intercambio.getRequest().getPath().value());
		cuerpo.put("codigo", codigo);
		if (campo != null) {
			cuerpo.put("campo", campo);
		}
		cuerpo.putAll(adicionales);
		byte[] bytes = jsonMapper.writeValueAsBytes(cuerpo);
		respuesta.setStatusCode(estado);
		respuesta.getHeaders().setContentType(PROBLEM_JSON);
		respuesta.getHeaders().setContentLength(bytes.length);
		return respuesta.writeWith(Mono.just(respuesta.bufferFactory().wrap(bytes)));
	}
}
