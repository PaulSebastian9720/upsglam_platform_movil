package ups.psn.jcr.comun;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.HttpStatus;

class PaginacionTest {

	@Test
	void sinLimiteUsaElPorDefecto() {
		assertThat(Paginacion.limite(null, 10)).isEqualTo(10);
		assertThat(Paginacion.limite("", 18)).isEqualTo(18);
		assertThat(Paginacion.limite("  ", 20)).isEqualTo(20);
	}

	@ParameterizedTest
	@ValueSource(strings = { "1", "10", "50", " 25 " })
	void aceptaLimitesDeUnoACincuenta(String texto) {
		assertThat(Paginacion.limite(texto, 10)).isBetween(1, 50);
	}

	@ParameterizedTest
	@ValueSource(strings = { "0", "-1", "51", "1000", "abc", "1.5", "99999999999" })
	void limiteFueraDeRangoOMalFormadoProduce422(String texto) {
		assertThatThrownBy(() -> Paginacion.limite(texto, 10))
				.isInstanceOfSatisfying(ErrorApi.class, e -> {
					assertThat(e.estado()).isEqualTo(HttpStatus.UNPROCESSABLE_CONTENT);
					assertThat(e.codigo()).isEqualTo("campo_invalido");
					assertThat(e.campo()).isEqualTo("limite");
				});
	}

	@Test
	void sinCursorEsLaPrimeraPagina() {
		assertThat(Paginacion.cursor(null)).isNull();
		assertThat(Paginacion.cursor("")).isNull();
	}

	@Test
	void conCursorLoDecodifica() {
		Cursor cursor = new Cursor(Instant.parse("2026-11-25T15:04:05Z"), UUID.randomUUID());

		assertThat(Paginacion.cursor(cursor.codificar())).isEqualTo(cursor);
	}

	@Test
	void cursorCorruptoProduce422() {
		assertThatThrownBy(() -> Paginacion.cursor("basura")).isInstanceOf(ErrorApi.class);
	}

	@Test
	void paginaConMasFilasQueElLimiteEntregaElLimiteYUnCursor() {
		List<Elemento> filas = List.of(elemento(3), elemento(2), elemento(1));

		Pagina<Elemento> pagina = Pagina.de(filas, 2, Elemento::cursor);

		assertThat(pagina.elementos()).containsExactly(filas.get(0), filas.get(1));
		assertThat(pagina.hayMas()).isTrue();
		assertThat(Cursor.decodificar(pagina.siguienteCursor())).isEqualTo(filas.get(1).cursor());
	}

	@Test
	void ultimaPaginaNoTieneCursor() {
		List<Elemento> filas = List.of(elemento(2), elemento(1));

		Pagina<Elemento> pagina = Pagina.de(filas, 2, Elemento::cursor);

		assertThat(pagina.elementos()).hasSize(2);
		assertThat(pagina.hayMas()).isFalse();
		assertThat(pagina.siguienteCursor()).isNull();
	}

	@Test
	void listaVaciaNoTieneCursor() {
		Pagina<Elemento> pagina = Pagina.de(List.of(), 10, Elemento::cursor);

		assertThat(pagina.elementos()).isEmpty();
		assertThat(pagina.hayMas()).isFalse();
		assertThat(pagina.siguienteCursor()).isNull();
	}

	private static Elemento elemento(int minutos) {
		return new Elemento(Instant.parse("2026-11-25T15:00:00Z").plusSeconds(60L * minutos), UUID.randomUUID());
	}

	private record Elemento(Instant fecha, UUID id) {
		Cursor cursor() {
			return new Cursor(fecha, id);
		}
	}
}
