package ups.psn.jcr.procesamientos;

/** Un kernel lanzado, tal como se guarda. */
record FilaKernel(int orden, String kernel, int bloqueX, int bloqueY, int gridX, int gridY, long hilos, double ms) {
}
