package ups.psn.jcr.comun;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Base64;
import java.util.UUID;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.HttpStatus;

class CursorTest {

	private static final Instant FECHA = Instant.parse("2026-11-25T15:04:05.123456Z");
	private static final UUID ID = UUID.fromString("3f2b1c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d");

	private static String codificarTexto(String texto) {
		return Base64.getUrlEncoder().withoutPadding().encodeToString(texto.getBytes(StandardCharsets.UTF_8));
	}

	@Test
	void idaYVueltaConservaFechaEId() {
		Cursor original = new Cursor(FECHA, ID);

		Cursor recuperado = Cursor.decodificar(original.codificar());

		assertThat(recuperado).isEqualTo(original);
		assertThat(recuperado.fecha()).isEqualTo(FECHA);
	}

	@Test
	void codificaFechaBarraYIdEnBase64UrlSinRelleno() {
		String codificado = new Cursor(FECHA, ID).codificar();

		assertThat(codificado).doesNotContain("=", "+", "/");
		assertThat(new String(Base64.getUrlDecoder().decode(codificado), StandardCharsets.UTF_8))
				.isEqualTo("2026-11-25T15:04:05.123456Z|3f2b1c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d");
	}

	@Test
	void aceptaElCursorConRelleno() {
		String conRelleno = Base64.getUrlEncoder()
				.encodeToString("2026-11-25T15:04:05Z|3f2b1c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d".getBytes(StandardCharsets.UTF_8));

		assertThat(Cursor.decodificar(conRelleno).id()).isEqualTo(ID);
	}

	@ParameterizedTest
	@ValueSource(strings = { "", "   ", "!!!no-es-base64!!!", "bm8tdGllbmUtc2VwYXJhZG9y" })
	void cursorCorruptoProduce422DeCursor(String texto) {
		assertThatThrownBy(() -> Cursor.decodificar(texto))
				.isInstanceOfSatisfying(ErrorApi.class, e -> {
					assertThat(e.estado()).isEqualTo(HttpStatus.UNPROCESSABLE_CONTENT);
					assertThat(e.codigo()).isEqualTo("campo_invalido");
					assertThat(e.campo()).isEqualTo("cursor");
				});
	}

	@Test
	void cursorNuloProduce422() {
		assertThatThrownBy(() -> Cursor.decodificar(null)).isInstanceOf(ErrorApi.class);
	}

	@Test
	void fechaInvalidaProduce422() {
		assertThatThrownBy(() -> Cursor.decodificar(codificarTexto("ayer|3f2b1c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d")))
				.isInstanceOf(ErrorApi.class);
	}

	@Test
	void idInvalidoProduce422() {
		assertThatThrownBy(() -> Cursor.decodificar(codificarTexto("2026-11-25T15:04:05Z|no-es-uuid")))
				.isInstanceOf(ErrorApi.class);
		assertThatThrownBy(() -> Cursor.decodificar(codificarTexto("2026-11-25T15:04:05Z|1-1-1-1-1")))
				.isInstanceOf(ErrorApi.class);
	}

	@Test
	void masDeUnSeparadorProduce422() {
		assertThatThrownBy(() -> Cursor.decodificar(
				codificarTexto("2026-11-25T15:04:05Z|3f2b1c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d|extra")))
				.isInstanceOf(ErrorApi.class);
	}

	@Test
	void sinFechaProduce422() {
		assertThatThrownBy(() -> Cursor.decodificar(codificarTexto("|3f2b1c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d")))
				.isInstanceOf(ErrorApi.class);
	}

	@Test
	void unCursorNoPuedeCrearseSinFechaOId() {
		assertThatThrownBy(() -> new Cursor(null, ID)).isInstanceOf(IllegalArgumentException.class);
		assertThatThrownBy(() -> new Cursor(FECHA, null)).isInstanceOf(IllegalArgumentException.class);
	}
}
