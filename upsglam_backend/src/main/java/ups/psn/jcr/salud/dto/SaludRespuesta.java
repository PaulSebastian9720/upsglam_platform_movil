package ups.psn.jcr.salud.dto;

/**
 * Estado del backend. {@code estado} vale {@code ok} solo si la base de datos responde.
 */
public record SaludRespuesta(String estado, String baseDeDatos) {

	public static final String OK = "ok";
	public static final String NO_DISPONIBLE = "no_disponible";

	public static SaludRespuesta de(boolean baseDeDatosDisponible) {
		String base = baseDeDatosDisponible ? OK : NO_DISPONIBLE;
		return new SaludRespuesta(base, base);
	}
}
