package ups.psn.jcr.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Datos para validar los tokens de Supabase Auth.
 *
 * @param emisor    valor esperado del claim {@code iss}
 * @param jwksUrl   dirección del conjunto de llaves públicas (ES256)
 * @param audiencia valor esperado del claim {@code aud}
 */
@ConfigurationProperties(prefix = "upsglam.seguridad")
public record SeguridadPropiedades(String emisor, String jwksUrl, String audiencia) {
}
