package ups.psn.jcr.eventos;

import java.time.Clock;

import org.springframework.boot.autoconfigure.condition.ConditionalOnMissingBean;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/** Propiedades y reloj de la difusión en tiempo real. */
@Configuration
@EnableConfigurationProperties(EventosPropiedades.class)
public class EventosConfig {

	@Bean
	@ConditionalOnMissingBean
	Clock relojEventos() {
		return Clock.systemUTC();
	}
}
