package ups.psn.jcr.publicaciones;

/**
 * Publicación que se acaba de eliminar: la clave de su imagen y si todavía existe el procesamiento
 * de origen, que en ese caso conserva el resultado en su historial.
 */
record PublicacionEliminada(String imagenClave, boolean conProcesamiento) {
}
