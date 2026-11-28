package ups.psn.jcr.perfiles;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyBoolean;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.ArgumentMatchers.matches;
import static org.mockito.Mockito.inOrder;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.mockito.ArgumentCaptor;
import org.mockito.InOrder;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import reactor.core.publisher.Mono;
import reactor.test.StepVerifier;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.integracion.ClienteStorage;
import ups.psn.jcr.perfiles.dto.ActualizarPerfilPeticion;

class PerfilesServiceTest {

	private static final UUID YO = UUID.fromString("11111111-1111-4111-8111-111111111111");
	private static final UUID OTRO = UUID.fromString("22222222-2222-4222-8222-222222222222");

	private PerfilesRepository repositorio;
	private ClienteStorage storage;
	private PerfilesService servicio;

	@BeforeEach
	void preparar() {
		repositorio = mock(PerfilesRepository.class);
		storage = mock(ClienteStorage.class);
		servicio = new PerfilesService(repositorio, storage);
	}

	private static FilaPerfil fila(UUID id, String correo) {
		return new FilaPerfil(id, "paul_s", "Paul Sebastián", correo, "Fotografía", null, 4, 9, 3, false);
	}

	private static void esErrorApi(Throwable error, HttpStatus estado, String codigo, String campo) {
		assertThat(error).isInstanceOfSatisfying(ErrorApi.class, e -> {
			assertThat(e.estado()).isEqualTo(estado);
			assertThat(e.codigo()).isEqualTo(codigo);
			assertThat(e.campo()).isEqualTo(campo);
		});
	}

	// disponible -----------------------------------------------------------------------------

	@Test
	void usuarioLibreEstaDisponible() {
		when(repositorio.existeUsuario("nuevo_1")).thenReturn(Mono.just(false));

		StepVerifier.create(servicio.disponible("nuevo_1"))
				.assertNext(r -> {
					assertThat(r.usuario()).isEqualTo("nuevo_1");
					assertThat(r.disponible()).isTrue();
				})
				.verifyComplete();
	}

	@Test
	void usuarioOcupadoNoEstaDisponible() {
		when(repositorio.existeUsuario("PRUEBA_UNO")).thenReturn(Mono.just(true));

		StepVerifier.create(servicio.disponible("PRUEBA_UNO"))
				.assertNext(r -> assertThat(r.disponible()).isFalse())
				.verifyComplete();
	}

	@ParameterizedTest
	@ValueSource(strings = { "ab", "con espacio", "tilde_á", "veintiuno_caracteres_xx", "a-b-c", "" })
	void usuarioConFormatoInvalidoResponde422SinConsultarLaBase(String usuario) {
		StepVerifier.create(servicio.disponible(usuario))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "usuario"))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void usuarioAusenteResponde422() {
		StepVerifier.create(servicio.disponible(null))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "usuario"))
				.verify();
	}

	// perfil propio y ajeno ------------------------------------------------------------------

	@Test
	void perfilPropioIncluyeElCorreo() {
		when(repositorio.buscar(YO, YO, true)).thenReturn(Mono.just(fila(YO, "paul@ups.edu.ec")));

		StepVerifier.create(servicio.perfilPropio(YO))
				.assertNext(p -> {
					assertThat(p.id()).isEqualTo(YO.toString());
					assertThat(p.correo()).isEqualTo("paul@ups.edu.ec");
					assertThat(p.publicaciones()).isEqualTo(4);
					assertThat(p.meGusta()).isEqualTo(9);
					assertThat(p.seguidores()).isEqualTo(3);
					assertThat(p.loSigo()).isFalse();
				})
				.verifyComplete();
	}

	@Test
	void perfilPropioInexistenteResponde404() {
		when(repositorio.buscar(YO, YO, true)).thenReturn(Mono.empty());

		StepVerifier.create(servicio.perfilPropio(YO))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
	}

	@Test
	void perfilAjenoNuncaIncluyeElCorreo() {
		when(repositorio.buscar(OTRO, YO, false)).thenReturn(Mono.just(fila(OTRO, "no_debe_salir@ups.edu.ec")));

		StepVerifier.create(servicio.perfilDe(OTRO.toString(), YO))
				.assertNext(p -> {
					assertThat(p.id()).isEqualTo(OTRO.toString());
					assertThat(p.correo()).isNull();
				})
				.verifyComplete();
	}

	@Test
	void perfilAjenoInexistenteResponde404() {
		when(repositorio.buscar(OTRO, YO, false)).thenReturn(Mono.empty());

		StepVerifier.create(servicio.perfilDe(OTRO.toString(), YO))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
	}

	@Test
	void idQueNoEsUuidResponde404SinConsultarLaBase() {
		StepVerifier.create(servicio.perfilDe("no-es-uuid", YO))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verifyNoInteractions(repositorio);
	}

	// actualizar -------------------------------------------------------------------------------

	@Test
	void actualizaNombreYDescripcionRecortandoEspacios() {
		when(repositorio.actualizar(YO, "Paul Nuevo", "Mi descripción")).thenReturn(Mono.just(1L));
		when(repositorio.buscar(YO, YO, true)).thenReturn(Mono.just(fila(YO, "paul@ups.edu.ec")));

		StepVerifier.create(servicio.actualizar(YO,
				new ActualizarPerfilPeticion("   Paul Nuevo  ", "\tMi descripción \n", null, null)))
				.assertNext(p -> assertThat(p.correo()).isEqualTo("paul@ups.edu.ec"))
				.verifyComplete();
		verify(repositorio).actualizar(YO, "Paul Nuevo", "Mi descripción");
	}

	@Test
	void actualizaSoloLaDescripcionSinTocarElNombre() {
		when(repositorio.actualizar(eq(YO), isNull(), eq("Hola"))).thenReturn(Mono.just(1L));
		when(repositorio.buscar(YO, YO, true)).thenReturn(Mono.just(fila(YO, "paul@ups.edu.ec")));

		StepVerifier.create(servicio.actualizar(YO, new ActualizarPerfilPeticion(null, "Hola", null, null)))
				.expectNextCount(1)
				.verifyComplete();
	}

	@Test
	void descripcionVaciaLimpiaLaDescripcion() {
		when(repositorio.actualizar(eq(YO), isNull(), eq(""))).thenReturn(Mono.just(1L));
		when(repositorio.buscar(YO, YO, true)).thenReturn(Mono.just(fila(YO, "paul@ups.edu.ec")));

		StepVerifier.create(servicio.actualizar(YO, new ActualizarPerfilPeticion(null, "   ", null, null)))
				.expectNextCount(1)
				.verifyComplete();
		verify(repositorio).actualizar(eq(YO), isNull(), eq(""));
	}

	@ParameterizedTest
	@ValueSource(strings = { "", "  ", "ab", " ab ", "x" })
	void nombreDeMenosDeTresCaracteresResponde422(String nombre) {
		StepVerifier.create(servicio.actualizar(YO, new ActualizarPerfilPeticion(nombre, null, null, null)))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "nombre"))
				.verify();
		verify(repositorio, never()).actualizar(any(), any(), any());
	}

	@Test
	void nombreDeMasDeSesentaCaracteresResponde422() {
		String nombre = "n".repeat(61);

		StepVerifier.create(servicio.actualizar(YO, new ActualizarPerfilPeticion(nombre, null, null, null)))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "nombre"))
				.verify();
	}

	@Test
	void nombreDeSesentaCaracteresEsValido() {
		String nombre = "n".repeat(60);
		when(repositorio.actualizar(YO, nombre, null)).thenReturn(Mono.just(1L));
		when(repositorio.buscar(YO, YO, true)).thenReturn(Mono.just(fila(YO, "paul@ups.edu.ec")));

		StepVerifier.create(servicio.actualizar(YO, new ActualizarPerfilPeticion(nombre, null, null, null)))
				.expectNextCount(1)
				.verifyComplete();
	}

	@Test
	void descripcionDeMasDeCientoCincuentaCaracteresResponde422() {
		String descripcion = "d".repeat(151);

		StepVerifier.create(servicio.actualizar(YO, new ActualizarPerfilPeticion(null, descripcion, null, null)))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "descripcion"))
				.verify();
		verify(repositorio, never()).actualizar(any(), any(), any());
	}

	@Test
	void descripcionDeCientoCincuentaCaracteresEsValida() {
		String descripcion = "d".repeat(150);
		when(repositorio.actualizar(YO, null, descripcion)).thenReturn(Mono.just(1L));
		when(repositorio.buscar(YO, YO, true)).thenReturn(Mono.just(fila(YO, "paul@ups.edu.ec")));

		StepVerifier.create(servicio.actualizar(YO, new ActualizarPerfilPeticion(null, descripcion, null, null)))
				.expectNextCount(1)
				.verifyComplete();
	}

	@Test
	void laLongitudCuentaCaracteresUnicodeYNoUnidadesUtf16() {
		// 150 emojis ocupan 300 unidades UTF-16 pero son 150 caracteres para PostgreSQL.
		String descripcion = "😀".repeat(150);
		when(repositorio.actualizar(YO, null, descripcion)).thenReturn(Mono.just(1L));
		when(repositorio.buscar(YO, YO, true)).thenReturn(Mono.just(fila(YO, "paul@ups.edu.ec")));

		StepVerifier.create(servicio.actualizar(YO, new ActualizarPerfilPeticion(null, descripcion, null, null)))
				.expectNextCount(1)
				.verifyComplete();
	}

	@Test
	void enviarUsuarioResponde422SobreElCampoUsuario() {
		StepVerifier.create(servicio.actualizar(YO, new ActualizarPerfilPeticion("Paul", null, "otro", null)))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "usuario"))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void enviarCorreoResponde422SobreElCampoCorreo() {
		StepVerifier.create(servicio.actualizar(YO, new ActualizarPerfilPeticion("Paul", null, null, "a@b.c")))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "correo"))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void sinNingunCampoResponde422() {
		StepVerifier.create(servicio.actualizar(YO, new ActualizarPerfilPeticion(null, null, null, null)))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", null))
				.verify();
		verifyNoInteractions(repositorio);
	}

	@Test
	void actualizarUnPerfilInexistenteResponde404() {
		when(repositorio.actualizar(eq(YO), anyString(), any())).thenReturn(Mono.just(0L));

		StepVerifier.create(servicio.actualizar(YO, new ActualizarPerfilPeticion("Paul", null, null, null)))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();
		verify(repositorio, never()).buscar(any(), any(), anyBoolean());
	}

	// cambiarAvatar ----------------------------------------------------------------------------

	private static final String BASE_PUBLICA = "https://prueba.supabase.test/storage/v1/object/public/avatares/";

	private static byte[] jpeg(int tamano) {
		byte[] bytes = new byte[tamano];
		bytes[0] = (byte) 0xFF;
		bytes[1] = (byte) 0xD8;
		bytes[2] = (byte) 0xFF;
		return bytes;
	}

	private void prepararAvatar(String anterior) {
		when(storage.subir(any(), any(), any(), any())).thenReturn(Mono.empty());
		when(storage.urlPublica(eq("avatares"), anyString())).thenAnswer(i -> BASE_PUBLICA + i.getArgument(1));
		when(storage.rutaDeUrlPublica(eq("avatares"), anyString())).thenAnswer(i -> {
			String url = i.getArgument(1);
			return url.startsWith(BASE_PUBLICA) ? Optional.of(url.substring(BASE_PUBLICA.length())) : Optional.empty();
		});
		when(storage.eliminar(any(), any())).thenReturn(Mono.empty());
		when(repositorio.cambiarAvatar(eq(YO), anyString())).thenReturn(Mono.just(new AvatarAnterior(anterior)));
		when(repositorio.buscar(YO, YO, true)).thenReturn(Mono.just(fila(YO, "paul@ups.edu.ec")));
	}

	@Test
	void unAvatarValidoSeSubeConNombreNuevoYSeGuardaSuUrlPublica() {
		prepararAvatar(null);

		StepVerifier.create(servicio.cambiarAvatar(YO, jpeg(100)))
				.assertNext(p -> assertThat(p.id()).isEqualTo(YO.toString()))
				.verifyComplete();

		ArgumentCaptor<String> ruta = ArgumentCaptor.forClass(String.class);
		verify(storage).subir(eq("avatares"), ruta.capture(), eq(MediaType.IMAGE_JPEG), any());
		assertThat(ruta.getValue()).matches(YO + "/[0-9a-f-]{36}\\.jpg");
		verify(repositorio).cambiarAvatar(YO, BASE_PUBLICA + ruta.getValue());
		verify(storage, never()).eliminar(any(), any());
	}

	@Test
	void cadaCambioUsaUnNombreDistinto() {
		prepararAvatar(null);

		StepVerifier.create(servicio.cambiarAvatar(YO, jpeg(10)).then(servicio.cambiarAvatar(YO, jpeg(10)))).expectNextCount(1).verifyComplete();

		ArgumentCaptor<String> rutas = ArgumentCaptor.forClass(String.class);
		verify(storage, org.mockito.Mockito.times(2)).subir(any(), rutas.capture(), any(), any());
		assertThat(rutas.getAllValues()).doesNotHaveDuplicates();
	}

	@Test
	void elExtensionYElTipoSeTomanDelContenidoYNoDelCliente() {
		prepararAvatar(null);
		byte[] png = { (byte) 0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A, 0, 0 };

		StepVerifier.create(servicio.cambiarAvatar(YO, png)).expectNextCount(1).verifyComplete();

		verify(storage).subir(eq("avatares"), matches(YO + "/.+\\.png"), eq(MediaType.IMAGE_PNG), any());
	}

	@Test
	void elAvatarAnteriorPropioSeEliminaDespuesDeGuardarElNuevo() {
		String ruta = YO + "/anterior.png";
		prepararAvatar(BASE_PUBLICA + ruta);

		StepVerifier.create(servicio.cambiarAvatar(YO, jpeg(10))).expectNextCount(1).verifyComplete();

		InOrder orden = inOrder(storage, repositorio);
		orden.verify(storage).subir(eq("avatares"), anyString(), any(), any());
		orden.verify(repositorio).cambiarAvatar(eq(YO), anyString());
		orden.verify(storage).eliminar("avatares", List.of(ruta));
	}

	@Test
	void unAvatarAnteriorDeOtraCarpetaNoSeElimina() {
		prepararAvatar(BASE_PUBLICA + OTRO + "/ajeno.jpg");

		StepVerifier.create(servicio.cambiarAvatar(YO, jpeg(10))).expectNextCount(1).verifyComplete();

		verify(storage, never()).eliminar(any(), any());
	}

	@Test
	void unAvatarAnteriorQueNoEsDeEsteProyectoNoSeElimina() {
		prepararAvatar("https://otro.sitio.test/foto.jpg");

		StepVerifier.create(servicio.cambiarAvatar(YO, jpeg(10))).expectNextCount(1).verifyComplete();

		verify(storage, never()).eliminar(any(), any());
	}

	@Test
	void siNoSePuedeEliminarElAnteriorElCambioIgualSeCompleta() {
		prepararAvatar(BASE_PUBLICA + YO + "/anterior.png");
		when(storage.eliminar(any(), any())).thenReturn(Mono.error(
				new ErrorApi(HttpStatus.BAD_GATEWAY, "storage_no_disponible", "Storage no está disponible")));

		StepVerifier.create(servicio.cambiarAvatar(YO, jpeg(10)))
				.assertNext(p -> assertThat(p.id()).isEqualTo(YO.toString()))
				.verifyComplete();
	}

	@Test
	void unArchivoQueNoEsImagenResponde415SinTocarStorage() {
		StepVerifier.create(servicio.cambiarAvatar(YO, "esto es texto".getBytes(StandardCharsets.UTF_8)))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.UNSUPPORTED_MEDIA_TYPE, "formato_no_admitido", null))
				.verify();
		verifyNoInteractions(storage, repositorio);
	}

	@Test
	void unArchivoVacioResponde415() {
		StepVerifier.create(servicio.cambiarAvatar(YO, new byte[0]))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.UNSUPPORTED_MEDIA_TYPE, "formato_no_admitido", null))
				.verify();
		verifyNoInteractions(storage, repositorio);
	}

	@Test
	void masDeDosMegabytesResponde413SinTocarStorage() {
		StepVerifier.create(servicio.cambiarAvatar(YO, jpeg(PerfilesService.AVATAR_MAXIMO_BYTES + 1)))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.CONTENT_TOO_LARGE, "archivo_muy_grande", null))
				.verify();
		verifyNoInteractions(storage, repositorio);
	}

	@Test
	void dosMegabytesExactosSeAceptan() {
		prepararAvatar(null);

		StepVerifier.create(servicio.cambiarAvatar(YO, jpeg(PerfilesService.AVATAR_MAXIMO_BYTES)))
				.expectNextCount(1)
				.verifyComplete();
	}

	@Test
	void siStorageFallaAlSubirSePropagaElErrorSinTocarLaBase() {
		when(storage.subir(any(), any(), any(), any())).thenReturn(Mono.error(
				new ErrorApi(HttpStatus.BAD_GATEWAY, "storage_no_disponible", "Storage no está disponible")));

		StepVerifier.create(servicio.cambiarAvatar(YO, jpeg(10)))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.BAD_GATEWAY, "storage_no_disponible", null))
				.verify();
		verifyNoInteractions(repositorio);
		verify(storage, never()).eliminar(any(), any());
	}

	@Test
	void siElPerfilNoExisteResponde404YEliminaElArchivoSubido() {
		prepararAvatar(null);
		when(repositorio.cambiarAvatar(eq(YO), anyString())).thenReturn(Mono.empty());

		StepVerifier.create(servicio.cambiarAvatar(YO, jpeg(10)))
				.expectErrorSatisfies(e -> esErrorApi(e, HttpStatus.NOT_FOUND, "no_encontrado", null))
				.verify();

		ArgumentCaptor<String> ruta = ArgumentCaptor.forClass(String.class);
		verify(storage).subir(any(), ruta.capture(), any(), any());
		verify(storage).eliminar("avatares", List.of(ruta.getValue()));
	}

	@Test
	void siLaBaseFallaSePropagaElErrorYSeEliminaElArchivoSubido() {
		prepararAvatar(null);
		when(repositorio.cambiarAvatar(eq(YO), anyString())).thenReturn(Mono.error(new IllegalStateException("base caída")));

		StepVerifier.create(servicio.cambiarAvatar(YO, jpeg(10)))
				.expectError(IllegalStateException.class)
				.verify();

		ArgumentCaptor<String> ruta = ArgumentCaptor.forClass(String.class);
		verify(storage).subir(any(), ruta.capture(), any(), any());
		verify(storage).eliminar("avatares", List.of(ruta.getValue()));
	}
}
