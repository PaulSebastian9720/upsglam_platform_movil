package ups.psn.jcr.comun;

import java.util.Map;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Mono;

/** Rutas que solo existen en las pruebas, para ejercitar la seguridad y los errores. */
@RestController
class RutaPruebaController {

	record Cuerpo(@NotBlank(message = "El nombre es obligatorio") @Size(max = 5, message = "Admite hasta 5 caracteres") String nombre) {
	}

	@GetMapping("/protegida")
	Mono<Map<String, String>> protegida(@AuthenticationPrincipal Jwt jwt) {
		return Mono.just(Map.of("usuario", jwt.getSubject()));
	}

	@PostMapping("/validacion")
	Mono<Cuerpo> validacion(@Valid @RequestBody Cuerpo cuerpo) {
		return Mono.just(cuerpo);
	}

	@GetMapping("/negocio")
	Mono<String> negocio() {
		return Mono.error(new ErrorApi(HttpStatus.CONFLICT, "ya_publicado", "El procesamiento ya tiene una publicación"));
	}

	@GetMapping("/con-adicionales")
	Mono<String> conAdicionales() {
		return Mono.error(new ErrorApi(HttpStatus.UNPROCESSABLE_CONTENT, "imagen_muy_pequena", "Imagen pequeña") {
			@Override
			public Map<String, String> adicionales() {
				return Map.of("procesamientoId", "abc");
			}
		});
	}

	@GetMapping("/explota")
	Mono<String> explota() {
		return Mono.error(new IllegalStateException("clave=secreta org.postgresql.Driver"));
	}
}
