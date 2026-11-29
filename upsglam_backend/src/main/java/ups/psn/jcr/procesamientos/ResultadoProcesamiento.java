package ups.psn.jcr.procesamientos;

import ups.psn.jcr.procesamientos.dto.ProcesamientoRespuesta;

/**
 * Resultado de {@code POST /procesamientos}.
 *
 * @param procesamiento el procesamiento que se entrega
 * @param reutilizado   {@code true} si ya existía y no se creó ninguno (responde 200); {@code false}
 *                      si se creó uno nuevo (responde 201)
 */
public record ResultadoProcesamiento(ProcesamientoRespuesta procesamiento, boolean reutilizado) {
}
