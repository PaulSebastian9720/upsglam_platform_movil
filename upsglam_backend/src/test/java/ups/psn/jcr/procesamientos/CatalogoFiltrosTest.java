package ups.psn.jcr.procesamientos;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.math.BigDecimal;
import java.util.List;

import org.junit.jupiter.api.Test;
import ups.psn.jcr.procesamientos.FiltrosPropiedades.Filtro;
import ups.psn.jcr.procesamientos.FiltrosPropiedades.Parametro;
import ups.psn.jcr.procesamientos.dto.ParametroRespuesta;

class CatalogoFiltrosTest {

	private static CatalogoFiltros con(Parametro... parametros) {
		return new CatalogoFiltros(new FiltrosPropiedades(List.of(new Filtro("f", List.of(parametros)))));
	}

	private static Parametro numero(String minimo, String maximo, String defecto) {
		return new Parametro("p", "numero", null, new BigDecimal(minimo), new BigDecimal(maximo), defecto);
	}

	@Test
	void elCatalogoRealTieneLosSeisFiltrosEnOrden() {
		assertThat(CatalogoDePrueba.catalogo().listar())
				.extracting(f -> f.filtro())
				.containsExactly("media", "nitidez", "laplaciano", "relieve", "ups", "cromatica");
	}

	@Test
	void unaOpcionPublicaSusValoresYUnNumeroSusLimites() {
		CatalogoFiltros catalogo = CatalogoDePrueba.catalogo();

		ParametroRespuesta nivel = catalogo.listar().get(0).parametros().get(0);
		assertThat(nivel.nombre()).isEqualTo("nivel");
		assertThat(nivel.tipo()).isEqualTo("opcion");
		assertThat(nivel.valores()).containsExactly("bajo", "medio", "fuerte");
		assertThat(nivel.minimo()).isNull();
		assertThat(nivel.maximo()).isNull();
		assertThat(nivel.defecto()).isEqualTo("medio");

		ParametroRespuesta intensidad = catalogo.listar().get(2).parametros().get(0);
		assertThat(intensidad.tipo()).isEqualTo("numero");
		assertThat(intensidad.valores()).isNull();
		assertThat(intensidad.minimo()).isEqualByComparingTo("3");
		assertThat(intensidad.maximo()).isEqualByComparingTo("10");
		assertThat(intensidad.defecto()).isEqualTo(new BigDecimal("6"));
	}

	@Test
	void upsNoTieneParametros() {
		assertThat(CatalogoDePrueba.catalogo().buscar("ups")).get()
				.extracting(Filtro::parametros).asInstanceOf(org.assertj.core.api.InstanceOfAssertFactories.LIST).isEmpty();
	}

	@Test
	void buscarDistingueMayusculasYDevuelveVacioSiNoExiste() {
		CatalogoFiltros catalogo = CatalogoDePrueba.catalogo();

		assertThat(catalogo.buscar("cromatica")).isPresent();
		assertThat(catalogo.buscar("Cromatica")).isEmpty();
		assertThat(catalogo.buscar("desenfoque")).isEmpty();
		assertThat(catalogo.buscar(null)).isEmpty();
	}

	@Test
	void unCatalogoVacioEsValido() {
		assertThat(new CatalogoFiltros(new FiltrosPropiedades(null)).listar()).isEmpty();
	}

	@Test
	void rechazaUnDefectoFueraDeLosLimites() {
		assertThatThrownBy(() -> con(numero("0", "2", "3"))).isInstanceOf(IllegalStateException.class)
				.hasMessageContaining("f.p");
		assertThatThrownBy(() -> con(numero("0", "2", "-1"))).isInstanceOf(IllegalStateException.class);
	}

	@Test
	void rechazaLimitesInvertidosOAusentes() {
		assertThatThrownBy(() -> con(numero("5", "2", "3"))).isInstanceOf(IllegalStateException.class);
		assertThatThrownBy(() -> con(new Parametro("p", "numero", null, null, null, "1")))
				.isInstanceOf(IllegalStateException.class);
	}

	@Test
	void rechazaUnDefectoQueNoEsNumero() {
		assertThatThrownBy(() -> con(numero("0", "2", "mucho"))).isInstanceOf(IllegalStateException.class);
	}

	@Test
	void rechazaUnaOpcionSinValoresOConDefectoAjeno() {
		assertThatThrownBy(() -> con(new Parametro("p", "opcion", List.of(), null, null, "a")))
				.isInstanceOf(IllegalStateException.class);
		assertThatThrownBy(() -> con(new Parametro("p", "opcion", List.of("a", "b"), null, null, "c")))
				.isInstanceOf(IllegalStateException.class);
	}

	@Test
	void rechazaUnTipoDesconocidoYUnDefectoAusente() {
		assertThatThrownBy(() -> con(new Parametro("p", "texto", null, null, null, "a")))
				.isInstanceOf(IllegalStateException.class);
		assertThatThrownBy(() -> con(new Parametro("p", "opcion", List.of("a"), null, null, null)))
				.isInstanceOf(IllegalStateException.class);
	}

	@Test
	void rechazaNombresRepetidosOVacios() {
		Parametro uno = new Parametro("p", "opcion", List.of("a"), null, null, "a");
		assertThatThrownBy(() -> con(uno, uno)).isInstanceOf(IllegalStateException.class);
		assertThatThrownBy(() -> con(new Parametro(" ", "opcion", List.of("a"), null, null, "a")))
				.isInstanceOf(IllegalStateException.class);
		assertThatThrownBy(() -> new CatalogoFiltros(new FiltrosPropiedades(
				List.of(new Filtro("f", List.of()), new Filtro("f", List.of())))))
				.isInstanceOf(IllegalStateException.class);
		assertThatThrownBy(() -> new CatalogoFiltros(new FiltrosPropiedades(List.of(new Filtro(" ", List.of())))))
				.isInstanceOf(IllegalStateException.class);
	}
}
