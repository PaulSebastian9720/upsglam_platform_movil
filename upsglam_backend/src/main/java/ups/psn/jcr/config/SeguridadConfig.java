package ups.psn.jcr.config;

import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.security.config.annotation.web.reactive.EnableWebFluxSecurity;
import org.springframework.security.config.web.server.ServerHttpSecurity;
import org.springframework.security.oauth2.core.DelegatingOAuth2TokenValidator;
import org.springframework.security.oauth2.jose.jws.SignatureAlgorithm;
import org.springframework.security.oauth2.jwt.JwtValidators;
import org.springframework.security.oauth2.jwt.NimbusReactiveJwtDecoder;
import org.springframework.security.oauth2.jwt.ReactiveJwtDecoder;
import org.springframework.security.web.server.SecurityWebFilterChain;
import org.springframework.security.web.server.ServerAuthenticationEntryPoint;
import org.springframework.security.web.server.authorization.ServerAccessDeniedHandler;
import org.springframework.security.web.server.context.NoOpServerSecurityContextRepository;
import org.springframework.security.web.server.savedrequest.NoOpServerRequestCache;
import ups.psn.jcr.comun.EscritorProblemas;

/**
 * Servidor de recursos JWT: valida los tokens ES256 de Supabase Auth (emisor, firma por JWKS,
 * vigencia y audiencia). Solo {@code GET /api/salud} y {@code GET /api/usuarios/disponible} son públicas; el resto exige token.
 */
@Configuration
@EnableWebFluxSecurity
@EnableConfigurationProperties(SeguridadPropiedades.class)
public class SeguridadConfig {

	@Bean
	SecurityWebFilterChain cadenaDeSeguridad(ServerHttpSecurity http, ReactiveJwtDecoder decodificador,
			EscritorProblemas escritor) {
		ServerAuthenticationEntryPoint noAutenticado = (intercambio, error) -> escritor.escribir(intercambio,
				HttpStatus.UNAUTHORIZED, "no_autenticado", "Se requiere un token válido");
		ServerAccessDeniedHandler prohibido = (intercambio, error) -> escritor.escribir(intercambio,
				HttpStatus.FORBIDDEN, "prohibido", "La operación no está permitida");

		return http
				.csrf(ServerHttpSecurity.CsrfSpec::disable)
				.httpBasic(ServerHttpSecurity.HttpBasicSpec::disable)
				.formLogin(ServerHttpSecurity.FormLoginSpec::disable)
				.logout(ServerHttpSecurity.LogoutSpec::disable)
				.requestCache(cache -> cache.requestCache(NoOpServerRequestCache.getInstance()))
				.securityContextRepository(NoOpServerSecurityContextRepository.getInstance())
				.authorizeExchange(rutas -> rutas
						.pathMatchers(HttpMethod.GET, "/salud", "/usuarios/disponible").permitAll()
						.anyExchange().authenticated())
				.exceptionHandling(errores -> errores
						.authenticationEntryPoint(noAutenticado)
						.accessDeniedHandler(prohibido))
				.oauth2ResourceServer(recursos -> recursos
						.authenticationEntryPoint(noAutenticado)
						.accessDeniedHandler(prohibido)
						.jwt(jwt -> jwt.jwtDecoder(decodificador)))
				.build();
	}

	@Bean
	ReactiveJwtDecoder decodificadorJwt(SeguridadPropiedades propiedades) {
		NimbusReactiveJwtDecoder decodificador = NimbusReactiveJwtDecoder.withJwkSetUri(propiedades.jwksUrl())
				.jwsAlgorithm(SignatureAlgorithm.ES256)
				.build();
		decodificador.setJwtValidator(new DelegatingOAuth2TokenValidator<>(
				JwtValidators.createDefaultWithIssuer(propiedades.emisor()),
				new ValidadorAudiencia(propiedades.audiencia())));
		return decodificador;
	}
}
