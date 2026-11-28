package ups.psn.jcr.procesamientos;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Flux;
import ups.psn.jcr.procesamientos.dto.FiltroRespuesta;

@RestController
public class FiltrosController {

	private final CatalogoFiltros catalogo;

	public FiltrosController(CatalogoFiltros catalogo) {
		this.catalogo = catalogo;
	}

	/** Catálogo de filtros y parámetros; el mismo para cualquier usuario autenticado. */
	@GetMapping("/filtros")
	public Flux<FiltroRespuesta> filtros() {
		return Flux.fromIterable(catalogo.listar());
	}
}
