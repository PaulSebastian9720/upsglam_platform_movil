package ups.psn.jcr.perfiles;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyBoolean;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.HttpStatus;
import reactor.core.publisher.Mono;
import reactor.test.StepVerifier;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.perfiles.dto.ActualizarPerfilPeticion;

class PerfilesServiceTest {

	private static final UUID YO = UUID.fromString("11111111-1111-4111-8111-111111111111");
	private static final UUID OTRO = UUID.fromString("22222222-2222-4222-8222-222222222222");

	private PerfilesRepository repositorio;
	private PerfilesService servicio;

	@BeforeEach
	void preparar() {
		repositorio = mock(PerfilesRepository.class);
		servicio = new PerfilesService(repositorio);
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
}
