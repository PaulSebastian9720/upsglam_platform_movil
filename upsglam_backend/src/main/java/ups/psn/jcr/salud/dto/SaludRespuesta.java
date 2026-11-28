package ups.psn.jcr.salud.dto;

/**
 * Estado del backend. {@code estado} vale {@code ok} solo si la base de datos responde; la falta
 * de GPU no impide las funciones sociales y se informa únicamente en {@code gpu}.
 */
public record SaludRespuesta(String estado, String baseDeDatos, String gpu) {

	public static final String OK = "ok";
	public static final String NO_DISPONIBLE = "no_disponible";

	public static SaludRespuesta de(boolean baseDeDatosDisponible, boolean gpuDisponible) {
		return new SaludRespuesta(texto(baseDeDatosDisponible), texto(baseDeDatosDisponible), texto(gpuDisponible));
	}

	private static String texto(boolean disponible) {
		return disponible ? OK : NO_DISPONIBLE;
	}
}
