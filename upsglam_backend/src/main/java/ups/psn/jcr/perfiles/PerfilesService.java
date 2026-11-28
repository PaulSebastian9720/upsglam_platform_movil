package ups.psn.jcr.perfiles;

import java.util.List;
import java.util.UUID;
import java.util.regex.Pattern;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.comun.FormatoImagen;
import ups.psn.jcr.comun.Identificadores;
import ups.psn.jcr.integracion.ClienteStorage;
import ups.psn.jcr.perfiles.dto.ActualizarPerfilPeticion;
import ups.psn.jcr.perfiles.dto.DisponibleRespuesta;
import ups.psn.jcr.perfiles.dto.PerfilRespuesta;

/** Reglas de los perfiles: disponibilidad de usuario, perfil propio, perfiles ajenos y avatar. */
@Service
public class PerfilesService {

	static final Pattern FORMATO_USUARIO = Pattern.compile("^[A-Za-z0-9._]{3,20}$");
	static final int NOMBRE_MINIMO = 3;
	static final int NOMBRE_MAXIMO = 60;
	static final int DESCRIPCION_MAXIMA = 150;

	/** Tamaño máximo del avatar: el límite del bucket {@code avatares}. */
	public static final int AVATAR_MAXIMO_BYTES = 2 * 1024 * 1024;
	static final String BUCKET_AVATARES = "avatares";

	private static final Logger registro = LoggerFactory.getLogger(PerfilesService.class);

	private final PerfilesRepository repositorio;
	private final ClienteStorage storage;

	public PerfilesService(PerfilesRepository repositorio, ClienteStorage storage) {
		this.repositorio = repositorio;
		this.storage = storage;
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

	/**
	 * Cambia el avatar del usuario del token. Comprueba el tamaño y el formato por los bytes
	 * iniciales antes de tocar Storage; sube el archivo con un nombre nuevo, guarda su URL pública
	 * y, por último, elimina el avatar anterior. Si no se puede guardar la URL, elimina el archivo
	 * recién subido. Que falle la eliminación del avatar anterior no deshace el cambio: se registra
	 * y el archivo huérfano queda en el bucket.
	 */
	public Mono<PerfilRespuesta> cambiarAvatar(UUID actor, byte[] contenido) {
		return Mono.defer(() -> {
			if (contenido.length > AVATAR_MAXIMO_BYTES) {
				return Mono.error(new ErrorApi(HttpStatus.CONTENT_TOO_LARGE, "archivo_muy_grande",
						"El avatar admite hasta 2 MB"));
			}
			FormatoImagen formato = FormatoImagen.detectar(contenido).orElse(null);
			if (formato == null) {
				return Mono.error(new ErrorApi(HttpStatus.UNSUPPORTED_MEDIA_TYPE, "formato_no_admitido",
						"El avatar debe ser una imagen JPG, PNG o WEBP"));
			}
			String ruta = actor + "/" + UUID.randomUUID() + "." + formato.extension();
			return storage.subir(BUCKET_AVATARES, ruta, formato.tipo(), contenido)
					.then(Mono.defer(() -> repositorio.cambiarAvatar(actor, storage.urlPublica(BUCKET_AVATARES, ruta))
							.switchIfEmpty(Mono.error(noEncontrado()))
							.onErrorResume(error -> eliminarSinFallar(ruta).then(Mono.error(error)))))
					.flatMap(anterior -> eliminarAvatarAnterior(actor, anterior).then(perfilPropio(actor)));
		});
	}

	private Mono<Void> eliminarAvatarAnterior(UUID actor, AvatarAnterior anterior) {
		// Solo se elimina un archivo de la propia carpeta del usuario, aunque la URL guardada diga otra cosa.
		return Mono.justOrEmpty(storage.rutaDeUrlPublica(BUCKET_AVATARES, anterior.url()))
				.filter(ruta -> ruta.startsWith(actor + "/"))
				.flatMap(this::eliminarSinFallar);
	}

	private Mono<Void> eliminarSinFallar(String ruta) {
		return storage.eliminar(BUCKET_AVATARES, List.of(ruta))
				.onErrorResume(error -> {
					registro.warn("No se pudo eliminar un archivo de avatares: {}", error.getMessage());
					return Mono.empty();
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
