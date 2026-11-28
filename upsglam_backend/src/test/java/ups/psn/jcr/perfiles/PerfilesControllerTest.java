package ups.psn.jcr.perfiles;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.reactive.server.SecurityMockServerConfigurers.mockJwt;

import java.util.UUID;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webflux.test.autoconfigure.WebFluxTest;
import org.springframework.context.annotation.Import;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.http.HttpStatus;
import org.springframework.http.client.MultipartBodyBuilder;
import org.springframework.http.MediaType;
import org.springframework.security.oauth2.jwt.ReactiveJwtDecoder;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.reactive.server.WebTestClient;
import org.springframework.web.reactive.function.BodyInserters;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.comun.EscritorProblemas;
import ups.psn.jcr.comun.ManejadorErrores;
import ups.psn.jcr.config.JacksonConfig;
import ups.psn.jcr.config.SeguridadConfig;
import ups.psn.jcr.perfiles.dto.ActualizarPerfilPeticion;
import ups.psn.jcr.perfiles.dto.DisponibleRespuesta;
import ups.psn.jcr.perfiles.dto.PerfilRespuesta;

@WebFluxTest(PerfilesController.class)
@Import({ SeguridadConfig.class, EscritorProblemas.class, ManejadorErrores.class, JacksonConfig.class })
class PerfilesControllerTest {

	private static final String YO = "11111111-1111-4111-8111-111111111111";
	private static final String OTRO = "22222222-2222-4222-8222-222222222222";

	@Autowired
	WebTestClient cliente;

	@MockitoBean
	ReactiveJwtDecoder decodificador;

	@MockitoBean
	PerfilesService servicio;

	private WebTestClient conSesion() {
		return cliente.mutateWith(mockJwt().jwt(jwt -> jwt.subject(YO)));
	}

	private static PerfilRespuesta perfil(String id, String correo) {
		return new PerfilRespuesta(id, "paul_s", "Paul Sebastián", correo, "Fotografía", null, 4, 9, 3, false);
	}

	// GET /usuarios/disponible -----------------------------------------------------------------

	@Test
	void disponibleEsPublicaYResponde200SinToken() {
		when(servicio.disponible("nuevo_1")).thenReturn(Mono.just(new DisponibleRespuesta("nuevo_1", true)));

		cliente.get().uri("/usuarios/disponible?usuario=nuevo_1")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.usuario").isEqualTo("nuevo_1")
				.jsonPath("$.disponible").isEqualTo(true);
	}

	@Test
	void disponibleOcupadoResponde200ConFalse() {
		when(servicio.disponible("PRUEBA_UNO")).thenReturn(Mono.just(new DisponibleRespuesta("PRUEBA_UNO", false)));

		cliente.get().uri("/usuarios/disponible?usuario=PRUEBA_UNO")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.disponible").isEqualTo(false);
	}

	@Test
	void disponibleConFormatoInvalidoResponde422() {
		when(servicio.disponible("a b")).thenReturn(Mono.error(
				new ErrorApi(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "Formato inválido", "usuario")));

		cliente.get().uri("/usuarios/disponible?usuario={u}", "a b")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("campo_invalido")
				.jsonPath("$.campo").isEqualTo("usuario");
	}

	@Test
	void disponibleSinElParametroLlegaAlServicioParaResponder422() {
		when(servicio.disponible(null)).thenReturn(Mono.error(
				new ErrorApi(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "Formato inválido", "usuario")));

		cliente.get().uri("/usuarios/disponible")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectBody()
				.jsonPath("$.campo").isEqualTo("usuario");
	}

	@Test
	void disponibleSoloAceptaGet() {
		cliente.post().uri("/usuarios/disponible?usuario=nuevo_1")
				.exchange()
				.expectStatus().isUnauthorized();
	}

	// GET /yo ----------------------------------------------------------------------------------

	@Test
	void perfilPropioSinTokenResponde401() {
		cliente.get().uri("/yo")
				.exchange()
				.expectStatus().isUnauthorized()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_autenticado");
		verifyNoInteractions(servicio);
	}

	@Test
	void perfilPropioUsaElSubDelTokenYDevuelveElEsquemaCompleto() {
		when(servicio.perfilPropio(UUID.fromString(YO))).thenReturn(Mono.just(perfil(YO, "paul@ups.edu.ec")));

		conSesion().get().uri("/yo")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.id").isEqualTo(YO)
				.jsonPath("$.usuario").isEqualTo("paul_s")
				.jsonPath("$.nombre").isEqualTo("Paul Sebastián")
				.jsonPath("$.correo").isEqualTo("paul@ups.edu.ec")
				.jsonPath("$.descripcion").isEqualTo("Fotografía")
				.jsonPath("$.avatarUrl").value(org.hamcrest.Matchers.nullValue())
				.jsonPath("$.publicaciones").isEqualTo(4)
				.jsonPath("$.meGusta").isEqualTo(9)
				.jsonPath("$.seguidores").isEqualTo(3)
				.jsonPath("$.loSigo").isEqualTo(false);
	}

	@Test
	void perfilPropioConAvatarNuloLoIncluyeComoNull() {
		when(servicio.perfilPropio(UUID.fromString(YO))).thenReturn(Mono.just(perfil(YO, "paul@ups.edu.ec")));

		conSesion().get().uri("/yo")
				.exchange()
				.expectBody(String.class)
				.value(cuerpo -> org.assertj.core.api.Assertions.assertThat(cuerpo).contains("\"avatarUrl\":null"));
	}

	// PATCH /yo --------------------------------------------------------------------------------

	@Test
	void actualizarSinTokenResponde401() {
		cliente.patch().uri("/yo")
				.contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"nombre\":\"Paul\"}")
				.exchange()
				.expectStatus().isUnauthorized();
		verifyNoInteractions(servicio);
	}

	@Test
	void actualizarPasaElCuerpoYElSubAlServicio() {
		when(servicio.actualizar(eq(UUID.fromString(YO)), any())).thenReturn(Mono.just(perfil(YO, "paul@ups.edu.ec")));

		conSesion().patch().uri("/yo")
				.contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"nombre\":\"Paul Nuevo\",\"descripcion\":\"Hola\"}")
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.id").isEqualTo(YO);

		verify(servicio).actualizar(UUID.fromString(YO), new ActualizarPerfilPeticion("Paul Nuevo", "Hola", null, null));
	}

	@Test
	void actualizarConUsuarioOCorreoLosEntregaAlServicioParaRechazarlos() {
		when(servicio.actualizar(any(), any())).thenReturn(Mono.error(
				new ErrorApi(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "El usuario no se puede cambiar", "usuario")));

		conSesion().patch().uri("/yo")
				.contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"usuario\":\"otro\",\"correo\":\"a@b.c\"}")
				.exchange()
				.expectStatus().isEqualTo(422)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("campo_invalido")
				.jsonPath("$.campo").isEqualTo("usuario");

		verify(servicio).actualizar(UUID.fromString(YO), new ActualizarPerfilPeticion(null, null, "otro", "a@b.c"));
	}

	@Test
	void actualizarConJsonMalFormadoResponde400() {
		conSesion().patch().uri("/yo")
				.contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{no es json")
				.exchange()
				.expectStatus().isBadRequest()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("cuerpo_invalido");
		verifyNoInteractions(servicio);
	}

	@Test
	void actualizarSinCuerpoResponde400() {
		conSesion().patch().uri("/yo")
				.exchange()
				.expectStatus().isBadRequest()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("cuerpo_invalido");
	}

	@Test
	void actualizarConUnCampoDeTipoEquivocadoResponde400() {
		conSesion().patch().uri("/yo")
				.contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"nombre\":[\"lista\"]}")
				.exchange()
				.expectStatus().isBadRequest()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("cuerpo_invalido");
	}

	@ParameterizedTest
	@ValueSource(strings = { "{\"nombre\":12345}", "{\"descripcion\":true}", "{\"nombre\":1.5}",
			"{\"nombre\":{\"a\":1}}" })
	void actualizarConUnEscalarDeOtroTipoNoSeConvierteYResponde400(String cuerpo) {
		conSesion().patch().uri("/yo")
				.contentType(MediaType.APPLICATION_JSON)
				.bodyValue(cuerpo)
				.exchange()
				.expectStatus().isBadRequest()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("cuerpo_invalido");
		verifyNoInteractions(servicio);
	}

	// PUT /yo/avatar ---------------------------------------------------------------------------

	private static MultipartBodyBuilder archivo(String parte, byte[] contenido) {
		MultipartBodyBuilder cuerpo = new MultipartBodyBuilder();
		cuerpo.part(parte, new ByteArrayResource(contenido) {
			@Override
			public String getFilename() {
				return "foto.bin";
			}
		}).contentType(MediaType.APPLICATION_OCTET_STREAM);
		return cuerpo;
	}

	private static byte[] jpeg(int tamano) {
		byte[] bytes = new byte[tamano];
		bytes[0] = (byte) 0xFF;
		bytes[1] = (byte) 0xD8;
		bytes[2] = (byte) 0xFF;
		return bytes;
	}

	@Test
	void avatarSinTokenResponde401() {
		cliente.put().uri("/yo/avatar")
				.contentType(MediaType.MULTIPART_FORM_DATA)
				.body(BodyInserters.fromMultipartData(archivo("imagen", jpeg(10)).build()))
				.exchange()
				.expectStatus().isUnauthorized()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_autenticado");
		verifyNoInteractions(servicio);
	}

	@Test
	void avatarValidoPasaLosBytesYElSubAlServicio() {
		byte[] contenido = jpeg(3000);
		when(servicio.cambiarAvatar(eq(UUID.fromString(YO)), any())).thenReturn(Mono.just(perfil(YO, "paul@ups.edu.ec")));

		conSesion().put().uri("/yo/avatar")
				.contentType(MediaType.MULTIPART_FORM_DATA)
				.body(BodyInserters.fromMultipartData(archivo("imagen", contenido).build()))
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.id").isEqualTo(YO)
				.jsonPath("$.correo").isEqualTo("paul@ups.edu.ec");

		verify(servicio).cambiarAvatar(eq(UUID.fromString(YO)), org.mockito.ArgumentMatchers.argThat(b -> java.util.Arrays.equals(b, contenido)));
	}

	@Test
	void avatarIgnoraLasPartesQueNoSonLaImagen() {
		byte[] contenido = jpeg(50);
		MultipartBodyBuilder cuerpo = archivo("imagen", contenido);
		cuerpo.part("comentario", "texto cualquiera");
		when(servicio.cambiarAvatar(any(), any())).thenReturn(Mono.just(perfil(YO, "paul@ups.edu.ec")));

		conSesion().put().uri("/yo/avatar")
				.contentType(MediaType.MULTIPART_FORM_DATA)
				.body(BodyInserters.fromMultipartData(cuerpo.build()))
				.exchange()
				.expectStatus().isOk();

		verify(servicio).cambiarAvatar(any(), org.mockito.ArgumentMatchers.argThat(b -> java.util.Arrays.equals(b, contenido)));
	}

	@Test
	void avatarSinLaParteImagenResponde400() {
		conSesion().put().uri("/yo/avatar")
				.contentType(MediaType.MULTIPART_FORM_DATA)
				.body(BodyInserters.fromMultipartData(archivo("otra", jpeg(10)).build()))
				.exchange()
				.expectStatus().isBadRequest()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("cuerpo_invalido");
		verifyNoInteractions(servicio);
	}

	@Test
	void avatarConImagenComoCampoDeTextoResponde400() {
		MultipartBodyBuilder cuerpo = new MultipartBodyBuilder();
		cuerpo.part("imagen", "no soy un archivo");

		conSesion().put().uri("/yo/avatar")
				.contentType(MediaType.MULTIPART_FORM_DATA)
				.body(BodyInserters.fromMultipartData(cuerpo.build()))
				.exchange()
				.expectStatus().isBadRequest()
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("cuerpo_invalido");
		verifyNoInteractions(servicio);
	}

	@Test
	void avatarDeMasDeDosMegabytesResponde413SinLlegarAlServicio() {
		conSesion().put().uri("/yo/avatar")
				.contentType(MediaType.MULTIPART_FORM_DATA)
				.body(BodyInserters.fromMultipartData(archivo("imagen", jpeg(PerfilesService.AVATAR_MAXIMO_BYTES + 1)).build()))
				.exchange()
				.expectStatus().isEqualTo(413)
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("archivo_muy_grande");
		verifyNoInteractions(servicio);
	}

	@Test
	void avatarQueNoEsImagenSeResponde415ConElErrorDelServicio() {
		when(servicio.cambiarAvatar(any(), any())).thenReturn(Mono.error(
				new ErrorApi(HttpStatus.UNSUPPORTED_MEDIA_TYPE, "formato_no_admitido", "El avatar debe ser una imagen")));

		conSesion().put().uri("/yo/avatar")
				.contentType(MediaType.MULTIPART_FORM_DATA)
				.body(BodyInserters.fromMultipartData(archivo("imagen", "texto".getBytes()).build()))
				.exchange()
				.expectStatus().isEqualTo(415)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("formato_no_admitido");
	}

	@Test
	void avatarConStorageCaidoResponde502() {
		when(servicio.cambiarAvatar(any(), any())).thenReturn(Mono.error(
				new ErrorApi(HttpStatus.BAD_GATEWAY, "storage_no_disponible", "Storage no está disponible")));

		conSesion().put().uri("/yo/avatar")
				.contentType(MediaType.MULTIPART_FORM_DATA)
				.body(BodyInserters.fromMultipartData(archivo("imagen", jpeg(10)).build()))
				.exchange()
				.expectStatus().isEqualTo(502)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("storage_no_disponible");
	}

	@Test
	void avatarConUnCuerpoQueNoEsMultipartNoLlegaAlServicio() {
		conSesion().put().uri("/yo/avatar")
				.contentType(MediaType.APPLICATION_JSON)
				.bodyValue("{\"imagen\":\"x\"}")
				.exchange()
				.expectStatus().isEqualTo(415)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("formato_no_admitido");
		verifyNoInteractions(servicio);
	}

	// GET /usuarios/{id} -----------------------------------------------------------------------

	@Test
	void perfilAjenoSinTokenResponde401() {
		cliente.get().uri("/usuarios/" + OTRO)
				.exchange()
				.expectStatus().isUnauthorized();
		verifyNoInteractions(servicio);
	}

	@Test
	void perfilAjenoNoIncluyeElCampoCorreo() {
		when(servicio.perfilDe(OTRO, UUID.fromString(YO))).thenReturn(Mono.just(perfil(OTRO, "oculto@ups.edu.ec").sinCorreo()));

		conSesion().get().uri("/usuarios/" + OTRO)
				.exchange()
				.expectStatus().isOk()
				.expectBody()
				.jsonPath("$.id").isEqualTo(OTRO)
				.jsonPath("$.usuario").isEqualTo("paul_s")
				.jsonPath("$.correo").doesNotExist()
				.jsonPath("$.loSigo").isEqualTo(false);
	}

	@Test
	void perfilInexistenteResponde404() {
		when(servicio.perfilDe(anyString(), any())).thenReturn(Mono.error(
				new ErrorApi(HttpStatus.NOT_FOUND, "no_encontrado", "El perfil no existe")));

		conSesion().get().uri("/usuarios/" + UUID.randomUUID())
				.exchange()
				.expectStatus().isNotFound()
				.expectHeader().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON)
				.expectBody()
				.jsonPath("$.codigo").isEqualTo("no_encontrado");
	}

	@Test
	void laRutaDisponibleTienePrioridadSobreElIdDeUsuario() {
		when(servicio.disponible("x_yz")).thenReturn(Mono.just(new DisponibleRespuesta("x_yz", true)));

		cliente.get().uri("/usuarios/disponible?usuario=x_yz")
				.exchange()
				.expectStatus().isOk();
		verify(servicio).disponible("x_yz");
	}
}
