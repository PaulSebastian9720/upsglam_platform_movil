package ups.psn.jcr.procesamientos.dto;

import java.util.List;

/** Filtro del catálogo publicado por {@code GET /filtros}. */
public record FiltroRespuesta(String filtro, List<ParametroRespuesta> parametros) {
}
