package ups.psn.jcr.procesamientos;

/** Procesamiento de una foto unido a sus métricas de GPU, que son {@code null} si no existen. */
record FilaFicha(FilaProcesamiento fila, FilaMetricas metricas) {
}
