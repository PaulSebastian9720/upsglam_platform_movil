package ups.psn.jcr.perfiles;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.time.Duration;
import java.time.Instant;
import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.http.MediaType;
import org.springframework.http.client.MultipartBodyBuilder;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.jwt.ReactiveJwtDecoder;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.reactive.server.WebTestClient;
import org.springframework.web.reactive.function.BodyInserters;
import reactor.core.publisher.Mono;
import ups.psn.jcr.perfiles.dto.PerfilRespuesta;

/**
 * Sube avatares contra un servidor Netty real: los límites de las partes multipart dependen de la
 * configuración de los códecs y no se reproducen con el servidor simulado de las pruebas de
 * controlador.
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
class AvatarServidorRealTest {

	private static final UUID YO = UUID.fromString("11111111-1111-4111-8111-111111111111");

	@LocalServerPort
	int puerto;

	@MockitoBean
	ReactiveJwtDecoder decodificador;

	@MockitoBean
	PerfilesService servicio;

	private WebTestClient cliente;

	@BeforeEach
	void preparar() {
		Jwt jwt = Jwt.withTokenValue("t").header("alg", "ES256").subject(YO.toString())
				.issuedAt(Instant.now()).expiresAt(Instant.now().plusSeconds(60)).build();
		when(decodificador.decode("t")).thenReturn(Mono.just(jwt));
		cliente = nuevoCliente();
	}

	/** Cada cliente tiene su propio grupo de conexiones: el servidor cierra la de un rechazo. */
	private WebTestClient nuevoCliente() {
		return WebTestClient.bindToServer().baseUrl("http://localhost:" + puerto + "/api")
				.defaultHeader("Authorization", "Bearer t")
				.responseTimeout(Duration.ofSeconds(30))
				.build();
	}

	private WebTestClient.ResponseSpec subir(int tamano) {
		byte[] contenido = new byte[tamano];
		contenido[0] = (byte) 0xFF;
		contenido[1] = (byte) 0xD8;
		contenido[2] = (byte) 0xFF;
		MultipartBodyBuilder cuerpo = new MultipartBodyBuilder();
		cuerpo.part("imagen", new ByteArrayResource(contenido) {
			@Override
			public String getFilename() {
				return "avatar.jpg";
			}
		}).contentType(MediaType.IMAGE_JPEG);
		return cliente.put().uri("/yo/avatar")
				.contentType(MediaType.MULTIPART_FORM_DATA)
				.body(BodyInserters.fromMultipartData(cuerpo.build()))
				.exchange();
	}

	@Test
	void unAvatarDeMasDeUnMegabytePeroDentroDelLimiteLlegaAlServicio() {
		int tamano = 1536 * 1024;
		when(servicio.cambiarAvatar(eq(YO), any())).thenReturn(Mono.just(
				new PerfilRespuesta(YO.toString(), "paul_s", "Paul", null, "", null, 0, 0, 0, false)));

		subir(tamano).expectStatus().isOk();

		verify(servicio).cambiarAvatar(eq(YO), org.mockito.ArgumentMatchers.argThat(b -> b.length == tamano));
	}

	@Test
	void unAvatarDeTresMegabytesResponde413ConElCodigoDeLaApi() {
		subir(3 * 1024 * 1024)
				.expectStatus().isEqualTo(413)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("archivo_muy_grande");
		verifyNoInteractions(servicio);
	}

	@Test
	void unaParteMayorQueElLimiteDeLosCodecsTambienResponde413ConElCodigoDeLaApi() {
		subir(30 * 1024 * 1024)
				.expectStatus().isEqualTo(413)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("archivo_muy_grande");
		verifyNoInteractions(servicio);
	}

	@Test
	void despuesDeUnRechazoElServidorSigueAtendiendo() {
		subir(3 * 1024 * 1024).expectStatus().isEqualTo(413);

		nuevoCliente().get().uri("/salud").exchange().expectStatus().value(estado -> assertThat(estado).isIn(200, 503));
	}
}
