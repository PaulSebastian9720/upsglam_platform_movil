package ups.psn.jcr.comun;

import static org.assertj.core.api.Assertions.assertThat;

import java.nio.charset.StandardCharsets;

import org.junit.jupiter.api.Test;
import org.springframework.core.io.buffer.DataBuffer;
import org.springframework.core.io.buffer.DefaultDataBufferFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.codec.multipart.FilePartEvent;
import org.springframework.http.codec.multipart.FormPartEvent;
import org.springframework.http.codec.multipart.PartEvent;
import reactor.core.publisher.Flux;
import reactor.test.StepVerifier;

class SubidasTest {

	private static final DefaultDataBufferFactory FABRICA = DefaultDataBufferFactory.sharedInstance;

	private static Flux<DataBuffer> trozos(String... textos) {
		return Flux.fromArray(textos).map(t -> FABRICA.wrap(t.getBytes(StandardCharsets.UTF_8)));
	}

	private static Flux<PartEvent> archivo(String nombre, String... trozos) {
		return FilePartEvent.create(nombre, nombre + ".bin", MediaType.APPLICATION_OCTET_STREAM, trozos(trozos))
				.cast(PartEvent.class);
	}

	private static void esErrorApi(Throwable error, HttpStatus estado, String codigo) {
		assertThat(error).isInstanceOfSatisfying(ErrorApi.class, e -> {
			assertThat(e.estado()).isEqualTo(estado);
			assertThat(e.codigo()).isEqualTo(codigo);
		});
	}

	@Test
	void reuneLosTrozosDelArchivo() {
		StepVerifier.create(Subidas.leerArchivo(archivo("imagen", "abc", "def", "ghi"), "imagen", 100))
				.assertNext(bytes -> assertThat(new String(bytes, StandardCharsets.UTF_8)).isEqualTo("abcdefghi"))
				.verifyComplete();
	}

	@Test
	void ignoraLasOtrasPartes() {
		Flux<PartEvent> partes = Flux.concat(archivo("otra", "no"), archivo("imagen", "si"), archivo("final", "no"));

		StepVerifier.create(Subidas.leerArchivo(partes, "imagen", 100))
				.assertNext(bytes -> assertThat(new String(bytes, StandardCharsets.UTF_8)).isEqualTo("si"))
				.verifyComplete();
	}

	@Test
	void aceptaUnArchivoDeExactamenteElMaximo() {
		StepVerifier.create(Subidas.leerArchivo(archivo("imagen", "1234567890"), "imagen", 10))
				.assertNext(bytes -> assertThat(bytes).hasSize(10))
				.verifyComplete();
	}

	@Test
	void unArchivoMayorQueElMaximoResponde413() {
		StepVerifier.create(Subidas.leerArchivo(archivo("imagen", "12345", "67890", "1"), "imagen", 10))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.CONTENT_TOO_LARGE, "archivo_muy_grande"))
				.verify();
	}

	@Test
	void consumeElCuerpoCompletoAunqueElArchivoSupereElMaximo() {
		java.util.concurrent.atomic.AtomicInteger consumidas = new java.util.concurrent.atomic.AtomicInteger();
		Flux<PartEvent> todas = Flux.concat(archivo("imagen", "12345", "67890", "1"), archivo("final", "x", "y"));
		long esperadas = todas.count().block();
		Flux<PartEvent> partes = todas.doOnNext(evento -> consumidas.incrementAndGet());

		StepVerifier.create(Subidas.leerArchivo(partes, "imagen", 10))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.CONTENT_TOO_LARGE, "archivo_muy_grande"))
				.verify();
		assertThat(consumidas.get()).isEqualTo(esperadas);
	}

	@Test
	void unaSegundaParteConElMismoNombreSeIgnora() {
		Flux<PartEvent> partes = Flux.concat(archivo("imagen", "primera"), archivo("imagen", "segunda"));

		StepVerifier.create(Subidas.leerArchivo(partes, "imagen", 100))
				.assertNext(bytes -> assertThat(new String(bytes, StandardCharsets.UTF_8)).isEqualTo("primera"))
				.verifyComplete();
	}

	@Test
	void sinLaParteEsperadaResponde400() {
		StepVerifier.create(Subidas.leerArchivo(archivo("otra", "abc"), "imagen", 100))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.BAD_REQUEST, "cuerpo_invalido"))
				.verify();
	}

	@Test
	void sinNingunaParteResponde400() {
		StepVerifier.create(Subidas.leerArchivo(Flux.empty(), "imagen", 100))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.BAD_REQUEST, "cuerpo_invalido"))
				.verify();
	}

	@Test
	void unCampoDeTextoConElNombreDeLaParteNoEsUnArchivo() {
		Flux<PartEvent> partes = FormPartEvent.create("imagen", "texto").flux().cast(PartEvent.class);

		StepVerifier.create(Subidas.leerArchivo(partes, "imagen", 100))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.BAD_REQUEST, "cuerpo_invalido"))
				.verify();
	}
}
