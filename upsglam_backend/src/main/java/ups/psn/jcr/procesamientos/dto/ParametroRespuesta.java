package ups.psn.jcr.procesamientos.dto;

import java.math.BigDecimal;
import java.util.List;

import com.fasterxml.jackson.annotation.JsonInclude;

/**
 * Parámetro de un filtro tal como lo publica {@code GET /filtros}. Un parámetro de tipo
 * {@code opcion} lleva {@code valores} y un parámetro de tipo {@code numero} lleva {@code minimo} y
 * {@code maximo}; los campos que no corresponden no se incluyen.
 *
 * @param defecto texto para una {@code opcion} y número para un {@code numero}
 */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record ParametroRespuesta(String nombre, String tipo, List<String> valores, BigDecimal minimo,
		BigDecimal maximo, Object defecto) {
}
