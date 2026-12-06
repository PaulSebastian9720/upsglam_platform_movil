package ups.psn.jcr.procesamientos;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.HashMap;
import java.util.Map;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.HttpStatus;
import ups.psn.jcr.comun.ErrorApi;

class ValidadorFiltrosTest {

	private final ValidadorFiltros validador = CatalogoDePrueba.validador();

	private static Map<String, String> partes(String... paresClaveValor) {
		Map<String, String> partes = new HashMap<>();
		for (int i = 0; i < paresClaveValor.length; i += 2) {
			partes.put(paresClaveValor[i], paresClaveValor[i + 1]);
		}
		return partes;
	}

	private void rechaza(String filtro, Map<String, String> parametros, String campo) {
		assertThatThrownBy(() -> validador.validar(filtro, parametros))
				.isInstanceOfSatisfying(ErrorApi.class, e -> {
					assertThat(e.estado()).isEqualTo(HttpStatus.UNPROCESSABLE_CONTENT);
					assertThat(e.codigo()).isEqualTo("parametro_invalido");
					assertThat(e.campo()).isEqualTo(campo);
				});
	}

	// Filtro ---------------------------------------------------------------------------------

	@Test
	void unFiltroSinParametrosOmitidosSeAceptaSinParametros() {
		for (String filtro : new String[] { "media", "nitidez", "laplaciano", "relieve", "ups", "cromatica" }) {
			SolicitudFiltro solicitud = validador.validar(filtro, Map.of());
			assertThat(solicitud.filtro()).isEqualTo(filtro);
			assertThat(solicitud.parametros()).isEmpty();
		}
	}

	@ParameterizedTest
	@ValueSource(strings = { "desenfoque", "Media", "MEDIA", "", "  ", "media ", "../ups" })
	void unFiltroDesconocidoSeRechazaConElCampoFiltro(String filtro) {
		rechaza(filtro, Map.of(), "filtro");
	}

	@Test
	void sinFiltroEsUnCuerpoInvalido() {
		assertThatThrownBy(() -> validador.validar(null, Map.of()))
				.isInstanceOfSatisfying(ErrorApi.class, e -> {
					assertThat(e.estado()).isEqualTo(HttpStatus.BAD_REQUEST);
					assertThat(e.codigo()).isEqualTo("cuerpo_invalido");
					assertThat(e.campo()).isEqualTo("filtro");
				});
	}

	// Opciones -------------------------------------------------------------------------------

	@ParameterizedTest
	@CsvSource({ "media, nivel, bajo", "media, nivel, medio", "media, nivel, fuerte",
			"cromatica, variante, horizontal", "cromatica, variante, vertical", "cromatica, variante, extremo" })
	void unaOpcionDelCatalogoSeAcepta(String filtro, String parametro, String valor) {
		assertThat(validador.validar(filtro, partes(parametro, valor)).parametros()).containsExactly(Map.entry(parametro, valor));
	}

	@ParameterizedTest
	@ValueSource(strings = { "extremo", "Medio", "MEDIO", "medio ", "", " ", "1", "9" })
	void unaOpcionInexistenteSeRechazaConSuCampo(String valor) {
		rechaza("media", partes("nivel", valor), "nivel");
	}

	@Test
	void laVarianteInexistenteSeRechazaConSuCampo() {
		rechaza("cromatica", partes("variante", "diagonal"), "variante");
	}

	// Números --------------------------------------------------------------------------------

	@ParameterizedTest
	@CsvSource({ "nitidez, 0, 0", "nitidez, 2, 2", "nitidez, 1.5, 1.5", "nitidez, 1.50, 1.5", "nitidez, 0.0, 0",
			"nitidez, ' 1 ', 1", "nitidez, 1e0, 1", "relieve, 0.25, 0.25", "laplaciano, 3, 3", "laplaciano, 10, 10",
			"laplaciano, 6.75, 6.75", "laplaciano, 10.0, 10" })
	void unNumeroDentroDelRangoSeAceptaNormalizado(String filtro, String valor, String normalizado) {
		assertThat(validador.validar(filtro, partes("intensidad", valor)).parametros())
				.containsExactly(Map.entry("intensidad", normalizado));
	}

	@ParameterizedTest
	@CsvSource({ "nitidez, -0.01", "nitidez, 2.01", "nitidez, 3", "nitidez, -1", "nitidez, 1e9", "relieve, 2.0001",
			"relieve, -5", "laplaciano, 2.99", "laplaciano, 0", "laplaciano, 10.01", "laplaciano, 11", "laplaciano, 1e999" })
	void unNumeroFueraDeRangoSeRechazaConSuCampo(String filtro, String valor) {
		rechaza(filtro, partes("intensidad", valor), "intensidad");
	}

	@ParameterizedTest
	@ValueSource(strings = { "alta", "", "  ", "NaN", "Infinity", "-Infinity", "1,5", "1..5", "0x1", "1 2", "true",
			"12345678901234567890123456789012345" })
	void unTipoEquivocadoSeRechazaConSuCampo(String valor) {
		rechaza("nitidez", partes("intensidad", valor), "intensidad");
		rechaza("laplaciano", partes("intensidad", valor), "intensidad");
	}

	// Parámetros que el filtro no usa --------------------------------------------------------

	@Test
	void ignoraLosParametrosQueElFiltroNoUsaAunqueSeanInvalidos() {
		Map<String, String> todos = partes("nivel", "inexistente", "intensidad", "abc", "variante", "diagonal");

		assertThat(validador.validar("ups", todos).parametros()).isEmpty();
		assertThat(validador.validar("media", partes("nivel", "bajo", "intensidad", "abc", "variante", "diagonal"))
				.parametros()).containsExactly(Map.entry("nivel", "bajo"));
		assertThat(validador.validar("cromatica", partes("nivel", "x", "intensidad", "99", "variante", "extremo"))
				.parametros()).containsExactly(Map.entry("variante", "extremo"));
		assertThat(validador.validar("nitidez", partes("nivel", "x", "intensidad", "2", "variante", "x"))
				.parametros()).containsExactly(Map.entry("intensidad", "2"));
	}

	@Test
	void unParametroUsadoPeroInvalidoSeRechazaAunqueLosOtrosEstenBien() {
		rechaza("media", partes("nivel", "x", "intensidad", "1", "variante", "extremo"), "nivel");
	}

	@Test
	void unParametroOmitidoNoSeEnviaYTomaElDefectoDelServicio() {
		Map<String, String> sinValor = new HashMap<>();
		sinValor.put("intensidad", null);

		assertThat(validador.validar("nitidez", sinValor).parametros()).isEmpty();
	}

	@Test
	void elResultadoNoSePuedeModificar() {
		SolicitudFiltro solicitud = validador.validar("media", partes("nivel", "bajo"));

		assertThatThrownBy(() -> solicitud.parametros().put("x", "y")).isInstanceOf(UnsupportedOperationException.class);
	}

	@Test
	void losParametrosAplicadosIncluyenElDefectoDeLosOmitidos() {
		assertThat(validador.aplicados("media", Map.of())).containsExactly(Map.entry("nivel", "medio"));
		assertThat(validador.aplicados("cromatica", Map.of("variante", "vertical")))
				.containsExactly(Map.entry("variante", "vertical"));
		assertThat(validador.aplicados("ups", Map.of("nivel", "fuerte"))).isEmpty();
	}

	@Test
	void losNumerosAplicadosSeEscribenEnFormaCanonica() {
		assertThat(validador.aplicados("nitidez", Map.of("intensidad", 1.0))).containsEntry("intensidad", "1");
		assertThat(validador.aplicados("nitidez", Map.of("intensidad", "1.50"))).containsEntry("intensidad", "1.5");
		assertThat(validador.aplicados("laplaciano", Map.of("intensidad", 6))).containsEntry("intensidad", "6");
		assertThat(validador.aplicados("laplaciano", Map.of())).containsEntry("intensidad", "6");
		assertThat(validador.aplicados("relieve", Map.of("intensidad", new java.math.BigDecimal("0.0"))))
				.containsEntry("intensidad", "0");
	}

	@Test
	void losParametrosAplicadosDeUnFiltroDesconocidoSonVacios() {
		assertThat(validador.aplicados("sepia", Map.of("nivel", "medio"))).isEmpty();
	}
}
