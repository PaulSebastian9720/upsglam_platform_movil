package ups.psn.jcr.procesamientos.dto;

import java.util.List;

/**
 * Un lanzamiento de kernel, en el orden en que ocurrió. Los kernels son de dos dimensiones:
 * {@code bloque} y {@code grid} tienen dos valores, y {@code hilos} es su producto.
 */
public record KernelRespuesta(int orden, String kernel, List<Integer> bloque, List<Integer> grid, long hilos,
		double ms) {
}
