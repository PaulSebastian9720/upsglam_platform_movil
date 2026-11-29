package ups.psn.jcr.procesamientos;

import java.util.UUID;

/** Un kernel lanzado y el procesamiento al que pertenece. */
record FilaKernelDe(UUID procesamiento, FilaKernel kernel) {
}
