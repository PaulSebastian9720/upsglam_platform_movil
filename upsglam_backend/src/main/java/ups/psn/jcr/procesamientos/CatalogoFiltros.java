package ups.psn.jcr.procesamientos;

import java.math.BigDecimal;
import java.util.HashSet;
import java.util.List;
import java.util.Optional;
import java.util.Set;

import org.springframework.stereotype.Service;
import ups.psn.jcr.procesamientos.FiltrosPropiedades.Filtro;
import ups.psn.jcr.procesamientos.FiltrosPropiedades.Parametro;
import ups.psn.jcr.procesamientos.dto.FiltroRespuesta;
import ups.psn.jcr.procesamientos.dto.ParametroRespuesta;

/**
 * Catálogo de filtros y parámetros admitidos. Se comprueba al iniciar la aplicación: un catálogo
 * incoherente (un valor por defecto fuera de sus límites, un tipo desconocido) impide arrancar en
 * lugar de rechazar solicitudes válidas más tarde.
 */
@Service
public class CatalogoFiltros {

	private final List<Filtro> filtros;

	public CatalogoFiltros(FiltrosPropiedades propiedades) {
		this.filtros = propiedades.catalogo();
		comprobar(filtros);
	}

	/** Filtro con ese nombre exacto, o vacío si no existe. */
	public Optional<Filtro> buscar(String nombre) {
		return filtros.stream().filter(filtro -> filtro.filtro().equals(nombre)).findFirst();
	}

	/** Catálogo en el formato de {@code GET /filtros}. */
	public List<FiltroRespuesta> listar() {
		return filtros.stream()
				.map(filtro -> new FiltroRespuesta(filtro.filtro(),
						filtro.parametros().stream().map(CatalogoFiltros::aRespuesta).toList()))
				.toList();
	}

	private static ParametroRespuesta aRespuesta(Parametro parametro) {
		if (Parametro.OPCION.equals(parametro.tipo())) {
			return new ParametroRespuesta(parametro.nombre(), parametro.tipo(), parametro.valores(), null, null,
					parametro.defecto());
		}
		return new ParametroRespuesta(parametro.nombre(), parametro.tipo(), null, parametro.minimo(),
				parametro.maximo(), new BigDecimal(parametro.defecto()));
	}

	private static void comprobar(List<Filtro> filtros) {
		Set<String> nombres = new HashSet<>();
		for (Filtro filtro : filtros) {
			if (filtro.filtro() == null || filtro.filtro().isBlank() || !nombres.add(filtro.filtro())) {
				throw incoherente("filtro sin nombre o repetido");
			}
			Set<String> parametros = new HashSet<>();
			for (Parametro parametro : filtro.parametros()) {
				String donde = filtro.filtro() + "." + parametro.nombre();
				if (parametro.nombre() == null || parametro.nombre().isBlank() || !parametros.add(parametro.nombre())) {
					throw incoherente("parámetro sin nombre o repetido en " + filtro.filtro());
				}
				if (parametro.defecto() == null) {
					throw incoherente(donde + " sin valor por defecto");
				}
				if (Parametro.OPCION.equals(parametro.tipo())) {
					if (parametro.valores().isEmpty() || !parametro.valores().contains(parametro.defecto())) {
						throw incoherente(donde + ": el valor por defecto no es uno de los valores");
					}
				} else if (Parametro.NUMERO.equals(parametro.tipo())) {
					comprobarNumero(donde, parametro);
				} else {
					throw incoherente(donde + ": tipo desconocido");
				}
			}
		}
	}

	private static void comprobarNumero(String donde, Parametro parametro) {
		if (parametro.minimo() == null || parametro.maximo() == null || parametro.minimo().compareTo(parametro.maximo()) > 0) {
			throw incoherente(donde + ": límites no válidos");
		}
		try {
			BigDecimal defecto = new BigDecimal(parametro.defecto());
			if (defecto.compareTo(parametro.minimo()) < 0 || defecto.compareTo(parametro.maximo()) > 0) {
				throw incoherente(donde + ": el valor por defecto está fuera de los límites");
			}
		} catch (NumberFormatException e) {
			throw incoherente(donde + ": el valor por defecto no es un número");
		}
	}

	private static IllegalStateException incoherente(String motivo) {
		return new IllegalStateException("Catálogo de filtros incoherente: " + motivo);
	}
}
