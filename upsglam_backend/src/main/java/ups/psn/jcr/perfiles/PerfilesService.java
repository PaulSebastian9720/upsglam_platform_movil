package ups.psn.jcr.perfiles;

import java.util.UUID;
import java.util.regex.Pattern;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.comun.Identificadores;
import ups.psn.jcr.perfiles.dto.ActualizarPerfilPeticion;
import ups.psn.jcr.perfiles.dto.DisponibleRespuesta;
import ups.psn.jcr.perfiles.dto.PerfilRespuesta;

/** Reglas de los perfiles: disponibilidad de usuario, perfil propio y perfiles ajenos. */
@Service
public class PerfilesService {

	static final Pattern FORMATO_USUARIO = Pattern.compile("^[A-Za-z0-9._]{3,20}$");
	static final int NOMBRE_MINIMO = 3;
	static final int NOMBRE_MAXIMO = 60;
	static final int DESCRIPCION_MAXIMA = 150;

	private final PerfilesRepository repositorio;

	public PerfilesService(PerfilesRepository repositorio) {
		this.repositorio = repositorio;
	}

	public Mono<DisponibleRespuesta> disponible(String usuario) {
		return Mono.defer(() -> {
			if (usuario == null || !FORMATO_USUARIO.matcher(usuario).matches()) {
				return Mono.error(invalido("usuario", "Usa de 3 a 20 letras, números, punto o _"));
			}
			return repositorio.existeUsuario(usuario)
					.map(existe -> new DisponibleRespuesta(usuario, !existe));
		});
	}

	/** Perfil del usuario del token, con su correo. */
	public Mono<PerfilRespuesta> perfilPropio(UUID actor) {
		return repositorio.buscar(actor, actor, true)
				.map(PerfilesService::aRespuesta)
				.switchIfEmpty(Mono.error(noEncontrado()));
	}

	/** Perfil de cualquier usuario, sin correo. */
	public Mono<PerfilRespuesta> perfilDe(String idTexto, UUID actor) {
		return Mono.defer(() -> repositorio.buscar(Identificadores.recurso(idTexto), actor, false))
				.map(fila -> aRespuesta(fila).sinCorreo())
				.switchIfEmpty(Mono.error(noEncontrado()));
	}

	/** Cambia el nombre y la descripción del usuario del token. */
	public Mono<PerfilRespuesta> actualizar(UUID actor, ActualizarPerfilPeticion peticion) {
		return Mono.defer(() -> {
			validarSoloEditables(peticion);
			String nombre = recortar(peticion.nombre());
			String descripcion = recortar(peticion.descripcion());
			if (nombre == null && descripcion == null) {
				return Mono.error(invalido(null, "Envía al menos el nombre o la descripción"));
			}
			if (nombre != null && (longitud(nombre) < NOMBRE_MINIMO || longitud(nombre) > NOMBRE_MAXIMO)) {
				return Mono.error(invalido("nombre", "Escribe tu nombre completo, de 3 a 60 caracteres"));
			}
			if (descripcion != null && longitud(descripcion) > DESCRIPCION_MAXIMA) {
				return Mono.error(invalido("descripcion", "La descripción admite hasta 150 caracteres"));
			}
			return repositorio.actualizar(actor, nombre, descripcion)
					.flatMap(filas -> filas == 0 ? Mono.<PerfilRespuesta>error(noEncontrado()) : perfilPropio(actor));
		});
	}

	private static void validarSoloEditables(ActualizarPerfilPeticion peticion) {
		if (peticion.usuario() != null) {
			throw invalido("usuario", "El usuario no se puede cambiar");
		}
		if (peticion.correo() != null) {
			throw invalido("correo", "El correo no se puede cambiar");
		}
	}

	private static PerfilRespuesta aRespuesta(FilaPerfil fila) {
		return new PerfilRespuesta(fila.id().toString(), fila.usuario(), fila.nombre(), fila.correo(),
				fila.descripcion(), fila.avatarUrl(), fila.publicaciones(), fila.meGusta(), fila.seguidores(),
				fila.loSigo());
	}

	private static String recortar(String texto) {
		return texto == null ? null : texto.strip();
	}

	/** Longitud en caracteres Unicode, igual que {@code char_length} de PostgreSQL. */
	private static int longitud(String texto) {
		return texto.codePointCount(0, texto.length());
	}

	private static ErrorApi invalido(String campo, String detalle) {
		return new ErrorApi(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", detalle, campo);
	}

	private static ErrorApi noEncontrado() {
		return new ErrorApi(HttpStatus.NOT_FOUND, "no_encontrado", "El perfil no existe");
	}
}
