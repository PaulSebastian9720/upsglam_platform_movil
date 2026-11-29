package ups.psn.jcr.procesamientos;

import java.time.Instant;
import java.util.UUID;

/**
 * Resultado de pedir un procesamiento sobre el original de otro procesamiento propio. La decisión
 * se toma en una sola transacción, con el grupo de procesamientos del original bloqueado.
 */
sealed interface ReservaOriginal {

	/**
	 * La solicitud no existía: se registró la fila en estado {@code aplicando}, con la clave del
	 * original compartido.
	 */
	record Nueva(String originalClave, Instant creado) implements ReservaOriginal {
	}

	/** Ya existe un procesamiento propio en {@code lista} con el mismo filtro y los mismos parámetros. */
	record Repetida(FilaProcesamiento fila) implements ReservaOriginal {
	}

	/** Hay una solicitud idéntica que todavía se está procesando. */
	record EnCurso(UUID id) implements ReservaOriginal {
	}
}
