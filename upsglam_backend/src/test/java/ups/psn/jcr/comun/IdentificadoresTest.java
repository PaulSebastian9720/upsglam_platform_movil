package ups.psn.jcr.comun;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.UUID;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.HttpStatus;

class IdentificadoresTest {

	@Test
	void convierteUnUuidValido() {
		UUID id = UUID.randomUUID();

		assertThat(Identificadores.recurso(id.toString())).isEqualTo(id);
	}

	@ParameterizedTest
	@ValueSource(strings = { "", "abc", "1-1-1-1-1", "3f2b1c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5", "../etc/passwd" })
	void unTextoQueNoEsUuidSeTrataComoInexistente(String texto) {
		assertThatThrownBy(() -> Identificadores.recurso(texto))
				.isInstanceOfSatisfying(ErrorApi.class, e -> {
					assertThat(e.estado()).isEqualTo(HttpStatus.NOT_FOUND);
					assertThat(e.codigo()).isEqualTo("no_encontrado");
				});
	}

	@Test
	void nuloSeTrataComoInexistente() {
		assertThatThrownBy(() -> Identificadores.recurso(null)).isInstanceOf(ErrorApi.class);
	}
}
