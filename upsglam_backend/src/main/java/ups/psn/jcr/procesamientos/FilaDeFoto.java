package ups.psn.jcr.procesamientos;

import java.time.Instant;
import java.util.UUID;

/**
 * Un procesamiento junto con la posición de su foto en la lista: la fecha y el id del procesamiento
 * más reciente del grupo, que son los que forman el cursor.
 */
record FilaDeFoto(FilaProcesamiento fila, Instant grupoCreado, UUID grupoId) {
}
