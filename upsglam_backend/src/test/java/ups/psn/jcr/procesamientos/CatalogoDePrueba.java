package ups.psn.jcr.procesamientos;

import java.io.IOException;
import java.util.List;

import org.springframework.boot.context.properties.bind.Binder;
import org.springframework.boot.context.properties.source.ConfigurationPropertySources;
import org.springframework.boot.env.YamlPropertySourceLoader;
import org.springframework.core.env.PropertySource;
import org.springframework.core.io.ClassPathResource;

/** Carga el catálogo real de {@code application.yaml}, sin arrancar la aplicación. */
final class CatalogoDePrueba {

	private CatalogoDePrueba() {
	}

	static FiltrosPropiedades propiedades() {
		try {
			List<PropertySource<?>> fuentes = new YamlPropertySourceLoader().load("application",
					new ClassPathResource("application.yaml"));
			return new Binder(ConfigurationPropertySources.from(fuentes.get(0)))
					.bind("upsglam.filtros", FiltrosPropiedades.class)
					.get();
		} catch (IOException e) {
			throw new IllegalStateException(e);
		}
	}

	static CatalogoFiltros catalogo() {
		return new CatalogoFiltros(propiedades());
	}

	static ValidadorFiltros validador() {
		return new ValidadorFiltros(catalogo());
	}
}
