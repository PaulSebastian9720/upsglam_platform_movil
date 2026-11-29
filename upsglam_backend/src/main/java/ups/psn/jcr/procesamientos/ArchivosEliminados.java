package ups.psn.jcr.procesamientos;

/**
 * Resultado de intentar eliminar un procesamiento propio: si se eliminó, las claves de sus
 * archivos y si estaba publicado, en cuyo caso el resultado pertenece a la publicación y no se
 * elimina; si estaba en {@code aplicando}, no se eliminó nada ({@code enCurso}).
 *
 * <p>El original lo comparten los procesamientos de una misma foto: {@code originalCompartido}
 * indica que otra fila lo sigue usando, de modo que su archivo no se elimina.
 */
record ArchivosEliminados(String originalClave, String resultadoClave, boolean publicado, boolean enCurso,
		boolean originalCompartido) {

	ArchivosEliminados(String originalClave, String resultadoClave, boolean publicado) {
		this(originalClave, resultadoClave, publicado, false, false);
	}

	/** El procesamiento existe, es propio y sigue en curso: no se tocó. */
	static ArchivosEliminados ocupado() {
		return new ArchivosEliminados(null, null, false, true, false);
	}
}
