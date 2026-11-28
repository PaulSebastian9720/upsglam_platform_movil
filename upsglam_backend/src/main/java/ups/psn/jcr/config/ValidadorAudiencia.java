package ups.psn.jcr.config;

import org.springframework.security.oauth2.core.OAuth2Error;
import org.springframework.security.oauth2.core.OAuth2TokenValidator;
import org.springframework.security.oauth2.core.OAuth2TokenValidatorResult;
import org.springframework.security.oauth2.jwt.Jwt;

/** Rechaza los tokens cuya audiencia no incluye la esperada o que no traen {@code sub}. */
public class ValidadorAudiencia implements OAuth2TokenValidator<Jwt> {

	private static final OAuth2Error AUDIENCIA_INVALIDA = new OAuth2Error("invalid_token",
			"La audiencia del token no es la esperada", null);
	private static final OAuth2Error SIN_USUARIO = new OAuth2Error("invalid_token", "El token no identifica a un usuario",
			null);

	private final String audiencia;

	public ValidadorAudiencia(String audiencia) {
		this.audiencia = audiencia;
	}

	@Override
	public OAuth2TokenValidatorResult validate(Jwt jwt) {
		if (jwt.getSubject() == null || jwt.getSubject().isBlank()) {
			return OAuth2TokenValidatorResult.failure(SIN_USUARIO);
		}
		if (jwt.getAudience() == null || !jwt.getAudience().contains(audiencia)) {
			return OAuth2TokenValidatorResult.failure(AUDIENCIA_INVALIDA);
		}
		return OAuth2TokenValidatorResult.success();
	}
}
