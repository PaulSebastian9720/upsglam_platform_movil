package ups.psn.jcr.perfiles.dto;

/**
 * Cuerpo de {@code PATCH /yo}. Solo {@code nombre} y {@code descripcion} son editables;
 * {@code usuario} y {@code correo} se declaran para poder rechazarlos con un error sobre ese
 * campo en lugar de ignorarlos en silencio.
 */
public record ActualizarPerfilPeticion(String nombre, String descripcion, String usuario, String correo) {
}
