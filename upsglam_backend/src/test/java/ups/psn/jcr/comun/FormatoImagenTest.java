package ups.psn.jcr.comun;

import static org.assertj.core.api.Assertions.assertThat;

import java.nio.charset.StandardCharsets;
import java.util.Optional;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.MediaType;

class FormatoImagenTest {

	private static byte[] bytes(int... valores) {
		byte[] resultado = new byte[valores.length];
		for (int i = 0; i < valores.length; i++) {
			resultado[i] = (byte) valores[i];
		}
		return resultado;
	}

	private static byte[] webp() {
		return "RIFF\u0010\u0000\u0000\u0000WEBPVP8 ".getBytes(StandardCharsets.ISO_8859_1);
	}

	@Test
	void reconoceJpegPorSusBytesIniciales() {
		assertThat(FormatoImagen.detectar(bytes(0xFF, 0xD8, 0xFF, 0xE0, 0, 0x10, 'J', 'F', 'I', 'F')))
				.contains(FormatoImagen.JPEG);
	}

	@Test
	void reconocePngPorSusBytesIniciales() {
		assertThat(FormatoImagen.detectar(bytes(0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13)))
				.contains(FormatoImagen.PNG);
	}

	@Test
	void reconoceWebpPorRiffYWebp() {
		assertThat(FormatoImagen.detectar(webp())).contains(FormatoImagen.WEBP);
	}

	@Test
	void unRiffQueNoEsWebpNoSeAdmite() {
		assertThat(FormatoImagen.detectar("RIFF\u0010\u0000\u0000\u0000WAVEfmt ".getBytes(StandardCharsets.ISO_8859_1)))
				.isEqualTo(Optional.empty());
	}

	@ParameterizedTest
	@ValueSource(strings = { "", "texto plano", "GIF89a", "<svg xmlns=\"http://www.w3.org/2000/svg\"/>", "%PDF-1.7", "MZ" })
	void noAdmiteContenidoQueNoEsJpgPngNiWebp(String contenido) {
		assertThat(FormatoImagen.detectar(contenido.getBytes(StandardCharsets.ISO_8859_1))).isEmpty();
	}

	@Test
	void noAdmiteFirmasIncompletasNiNulas() {
		assertThat(FormatoImagen.detectar(bytes(0xFF, 0xD8))).isEmpty();
		assertThat(FormatoImagen.detectar(bytes(0x89, 'P', 'N', 'G'))).isEmpty();
		assertThat(FormatoImagen.detectar("RIFF....WEB".getBytes(StandardCharsets.ISO_8859_1))).isEmpty();
		assertThat(FormatoImagen.detectar(null)).isEmpty();
	}

	@Test
	void cadaFormatoTieneTipoYExtension() {
		assertThat(FormatoImagen.JPEG.tipo()).isEqualTo(MediaType.IMAGE_JPEG);
		assertThat(FormatoImagen.JPEG.extension()).isEqualTo("jpg");
		assertThat(FormatoImagen.PNG.tipo()).isEqualTo(MediaType.IMAGE_PNG);
		assertThat(FormatoImagen.PNG.extension()).isEqualTo("png");
		assertThat(FormatoImagen.WEBP.tipo().toString()).isEqualTo("image/webp");
		assertThat(FormatoImagen.WEBP.extension()).isEqualTo("webp");
	}
}
