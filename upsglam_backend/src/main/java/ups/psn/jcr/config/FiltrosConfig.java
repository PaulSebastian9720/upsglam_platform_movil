package ups.psn.jcr.config;

import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Configuration;
import ups.psn.jcr.procesamientos.FiltrosPropiedades;

/** Registra el catálogo de filtros declarado en {@code upsglam.filtros}. */
@Configuration
@EnableConfigurationProperties(FiltrosPropiedades.class)
public class FiltrosConfig {
}
