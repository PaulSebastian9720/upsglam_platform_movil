package ups.psn.jcr.config;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Instant;
import java.util.List;

import org.junit.jupiter.api.Test;
import org.springframework.security.oauth2.jwt.Jwt;

class ValidadorAudienciaTest {

	private final ValidadorAudiencia validador = new ValidadorAudiencia("authenticated");

	private Jwt token(String sub, Object aud) {
		Jwt.Builder b = Jwt.withTokenValue("t").header("alg", "ES256")
				.issuedAt(Instant.now()).expiresAt(Instant.now().plusSeconds(60));
		if (sub != null) {
			b.subject(sub);
		}
		if (aud != null) {
			b.claim("aud", aud);
		}
		return b.build();
	}

	@Test
	void aceptaLaAudienciaEsperada() {
		assertThat(validador.validate(token("u1", List.of("authenticated"))).hasErrors()).isFalse();
	}

	@Test
	void aceptaLaAudienciaComoTexto() {
		assertThat(validador.validate(token("u1", "authenticated")).hasErrors()).isFalse();
	}

	@Test
	void rechazaOtraAudiencia() {
		assertThat(validador.validate(token("u1", List.of("anon"))).hasErrors()).isTrue();
	}

	@Test
	void rechazaTokenSinAudiencia() {
		assertThat(validador.validate(token("u1", null)).hasErrors()).isTrue();
	}

	@Test
	void rechazaTokenSinSub() {
		assertThat(validador.validate(token(null, List.of("authenticated"))).hasErrors()).isTrue();
	}
}
