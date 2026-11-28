package ups.psn.jcr.config;

import org.springframework.boot.jackson.autoconfigure.JsonMapperBuilderCustomizer;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import tools.jackson.databind.cfg.CoercionAction;
import tools.jackson.databind.cfg.CoercionInputShape;
import tools.jackson.databind.type.LogicalType;

/**
 * Ajustes de Jackson. Por defecto un número o un booleano se acepta donde se espera texto y se
 * convierte en silencio ({@code {"nombre":12345}} guardaría {@code "12345"}). Aquí se rechazan, de
 * modo que un campo con tipo equivocado responde 400 {@code cuerpo_invalido}, como indica la API.
 */
@Configuration
public class JacksonConfig {

	@Bean
	JsonMapperBuilderCustomizer rechazarTextoConTipoEquivocado() {
		return constructor -> constructor.withCoercionConfig(LogicalType.Textual, configuracion -> configuracion
				.setCoercion(CoercionInputShape.Integer, CoercionAction.Fail)
				.setCoercion(CoercionInputShape.Float, CoercionAction.Fail)
				.setCoercion(CoercionInputShape.Boolean, CoercionAction.Fail));
	}
}
