package ups.psn.jcr.procesamientos;

/**
 * Resultado de intentar eliminar un procesamiento propio: si se eliminó, las claves de sus
 * archivos y si estaba publicado, en cuyo caso el resultado pertenece a la publicación y no se
 * elimina; si estaba en {@code aplicando}, no se eliminó nada ({@code enCurso}).
 */
record ArchivosEliminados(String originalClave, String resultadoClave, boolean publicado, boolean enCurso) {

	ArchivosEliminados(String originalClave, String resultadoClave, boolean publicado) {
		this(originalClave, resultadoClave, publicado, false);
	}

	/** El procesamiento existe, es propio y sigue en curso: no se tocó. */
	static ArchivosEliminados ocupado() {
		return new ArchivosEliminados(null, null, false, true);
	}
}
