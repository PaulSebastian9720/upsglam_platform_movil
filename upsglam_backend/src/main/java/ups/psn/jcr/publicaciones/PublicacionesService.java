package ups.psn.jcr.publicaciones;

import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;
import java.util.regex.Pattern;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.Cursor;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.comun.Identificadores;
import ups.psn.jcr.comun.Pagina;
import ups.psn.jcr.comun.Paginacion;
import ups.psn.jcr.integracion.ClienteStorage;
import ups.psn.jcr.procesamientos.ProcesamientosService;
import ups.psn.jcr.publicaciones.dto.ActualizarPublicacionPeticion;
import ups.psn.jcr.publicaciones.dto.AutorRespuesta;
import ups.psn.jcr.publicaciones.dto.CrearPublicacionPeticion;
import ups.psn.jcr.publicaciones.dto.PublicacionRespuesta;
import ups.psn.jcr.social.EmisorEventosSociales;
import ups.psn.jcr.social.EventoSocial;

/**
 * Reglas de las publicaciones (api.md §7): publicar un procesamiento propio, Inicio, publicaciones
 * de un usuario, detalle, edición y eliminación. Toda lectura incluye la visibilidad y toda
 * modificación incluye al autor en la sentencia; una publicación privada ajena es indistinguible de
 * una inexistente y responde 404.
 */
@Service
public class PublicacionesService {

	/** Elementos de una página de Inicio cuando la aplicación no indica el límite. */
	public static final int LIMITE_INICIO = 10;

	/** Elementos de una página de las publicaciones de un usuario cuando no se indica el límite. */
	public static final int LIMITE_DE_USUARIO = 18;

	/** Longitud máxima del texto, en caracteres Unicode, igual que la restricción de la tabla. */
	static final int TEXTO_MAXIMO = 500;

	/** Firmas de URL simultáneas dentro de una misma página, para no saturar a Storage. */
	private static final int FIRMAS_SIMULTANEAS = 8;

	private static final Pattern FORMATO_UUID = Pattern
			.compile("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}");
	private static final Logger registro = LoggerFactory.getLogger(PublicacionesService.class);

	private final PublicacionesRepository repositorio;
	private final ClienteStorage storage;
	private final EmisorEventosSociales emisor;

	public PublicacionesService(PublicacionesRepository repositorio, ClienteStorage storage,
			EmisorEventosSociales emisor) {
		this.repositorio = repositorio;
		this.storage = storage;
		this.emisor = emisor;
	}

	/**
	 * Publica un procesamiento del usuario. La imagen de la publicación es el resultado del
	 * procesamiento; no se copia. Una publicación pública se difunde en tiempo real a los demás
	 * usuarios conectados; una privada no se difunde.
	 *
	 * @throws ErrorApi 422 {@code campo_invalido} si el cuerpo no es válido; 404 {@code no_encontrado}
	 *         si el procesamiento no existe o es ajeno; 409 {@code procesamiento_no_listo} si no está
	 *         en {@code lista}; 409 {@code ya_publicado} si ya tiene una publicación
	 */
	public Mono<PublicacionRespuesta> publicar(UUID actor, CrearPublicacionPeticion peticion) {
		return Mono.defer(() -> {
			UUID procesamiento = procesamientoDe(peticion.procesamientoId());
			String texto = textoValido(peticion.texto());
			boolean privada = Boolean.TRUE.equals(peticion.privada());
			return repositorio.publicar(procesamiento, actor, texto == null ? "" : texto, privada)
					.onErrorMap(DuplicateKeyException.class, e -> yaPublicado())
					.switchIfEmpty(Mono.error(() -> noEncontrada("El procesamiento no existe")))
					.flatMap(resultado -> {
						if (resultado.publicacionId() != null) {
							// La publicación ya está confirmada: se avisa aunque falle el detalle de la respuesta.
							if (!privada) {
								emitirNueva(resultado.publicacionId(), actor);
							}
							return detalleDe(resultado.publicacionId(), actor);
						}
						return Mono.error(resultado.yaPublicado() ? yaPublicado() : noListo());
					});
		});
	}

	/**
	 * Una página de Inicio: publicaciones públicas de todos los usuarios, de la más nueva a la más
	 * antigua. Las privadas no aparecen, ni siquiera para su autor.
	 */
	public Mono<Pagina<PublicacionRespuesta>> inicio(UUID actor, String limite, String cursor) {
		return Mono.defer(() -> {
			int cantidad = Paginacion.limite(limite, LIMITE_INICIO);
			Cursor posicion = Paginacion.cursor(cursor);
			return pagina(repositorio.inicio(actor, posicion, cantidad + 1), cantidad);
		});
	}

	/**
	 * Una página de las publicaciones de {@code id}. Las privadas solo se incluyen cuando {@code id}
	 * es el usuario del token. Si el usuario no existe, responde 404.
	 */
	public Mono<Pagina<PublicacionRespuesta>> deUsuario(UUID actor, String id, String limite, String cursor) {
		return Mono.defer(() -> {
			UUID autor = Identificadores.recurso(id);
			int cantidad = Paginacion.limite(limite, LIMITE_DE_USUARIO);
			Cursor posicion = Paginacion.cursor(cursor);
			return pagina(repositorio.deUsuario(autor, actor, posicion, cantidad + 1), cantidad)
					.flatMap(pagina -> pagina.elementos().isEmpty() && !autor.equals(actor)
							? repositorio.existePerfil(autor).flatMap(existe -> existe ? Mono.just(pagina)
									: Mono.<Pagina<PublicacionRespuesta>>error(noEncontrada("El usuario no existe")))
							: Mono.just(pagina));
		});
	}

	/** Una publicación; 404 si no existe o es privada y ajena. */
	public Mono<PublicacionRespuesta> detalle(UUID actor, String id) {
		return Mono.defer(() -> detalleDe(Identificadores.recurso(id), actor));
	}

	/**
	 * Cambia el texto y la privacidad de una publicación del usuario.
	 *
	 * @throws ErrorApi 422 {@code campo_invalido} si no se envía ningún campo o el texto es demasiado
	 *         largo; 403 {@code prohibido} si la publicación es pública y ajena; 404
	 *         {@code no_encontrado} si no existe o es privada y ajena
	 */
	public Mono<PublicacionRespuesta> actualizar(UUID actor, String id, ActualizarPublicacionPeticion peticion) {
		return Mono.defer(() -> {
			UUID publicacion = Identificadores.recurso(id);
			String texto = textoValido(peticion.texto());
			if (texto == null && peticion.privada() == null) {
				return Mono.error(invalido(null, "Envía al menos el texto o la privacidad"));
			}
			return repositorio.actualizar(publicacion, actor, texto, peticion.privada())
					.flatMap(filas -> filas == 0 ? this.<PublicacionRespuesta>noEsDelAutor(publicacion, actor)
							: detalleDe(publicacion, actor));
		});
	}

	/**
	 * Elimina una publicación del usuario con sus comentarios y me gusta. Su archivo de imagen se
	 * elimina si el procesamiento de origen ya no existe; si existe, se conserva en el historial.
	 *
	 * <p>La fila se elimina primero y devuelve si el procesamiento sigue existiendo, de modo que esa
	 * decisión y la eliminación son una sola operación. Si Storage falla después, la publicación ya
	 * no existe y el archivo queda sin referencia; se registra una advertencia con su clave y la
	 * respuesta sigue siendo 204. La operación continúa aunque la aplicación cierre la conexión.
	 */
	public Mono<Void> eliminar(UUID actor, String id) {
		return Mono.defer(() -> {
			UUID publicacion = Identificadores.recurso(id);
			return ProcesamientosService.protegido(repositorio.eliminar(publicacion, actor)
					.switchIfEmpty(Mono.defer(() -> this.<PublicacionEliminada>noEsDelAutor(publicacion, actor)))
					.flatMap(eliminada -> eliminada.conProcesamiento() ? Mono.<Void>empty()
							: eliminarImagen(eliminada.imagenClave(), actor)));
		});
	}

	// Auxiliares ---------------------------------------------------------------------------------

	/** Difunde una publicación pública nueva; un fallo del emisor se registra y no altera la respuesta. */
	private void emitirNueva(UUID publicacion, UUID autor) {
		try {
			emisor.emitir(new EventoSocial.PublicacionCreada(publicacion, autor, false));
		}
		catch (RuntimeException e) {
			registro.warn("No se pudo emitir la publicación nueva {}", publicacion);
		}
	}

	private Mono<PublicacionRespuesta> detalleDe(UUID id, UUID actor) {
		return repositorio.buscar(id, actor)
				.switchIfEmpty(Mono.error(() -> noEncontrada("La publicación no existe")))
				.flatMap(this::aRespuesta);
	}

	private Mono<Pagina<PublicacionRespuesta>> pagina(Flux<FilaPublicacion> consulta, int cantidad) {
		// Se pide una fila más que el límite para saber si quedan más sin una segunda consulta.
		return consulta.collectList().flatMap(filas -> {
			Pagina<FilaPublicacion> pagina = Pagina.de(filas, cantidad, fila -> new Cursor(fila.creada(), fila.id()));
			return Flux.fromIterable(pagina.elementos())
					.flatMapSequential(this::aRespuesta, FIRMAS_SIMULTANEAS)
					.collectList()
					.map(elementos -> new Pagina<>(elementos, pagina.siguienteCursor(), pagina.hayMas()));
		});
	}

	private Mono<PublicacionRespuesta> aRespuesta(FilaPublicacion fila) {
		String clave = fila.imagenClave();
		int corte = clave.indexOf('/');
		return storage.firmarUrl(clave.substring(0, corte), clave.substring(corte + 1))
				.map(url -> new PublicacionRespuesta(fila.id().toString(),
						new AutorRespuesta(fila.autorId().toString(), fila.autorUsuario(), fila.autorAvatarUrl()),
						url, clave, fila.filtro(), fila.texto(), fila.meGusta(), fila.meGustaMio(),
						fila.comentarios(), fila.privada(), fila.creada().truncatedTo(ChronoUnit.SECONDS)));
	}

	/**
	 * Una sentencia no afectó ninguna fila: el recurso no es del usuario. Si es visible para él (una
	 * publicación pública ajena), 403; si no existe o es privada y ajena, 404.
	 */
	private <T> Mono<T> noEsDelAutor(UUID publicacion, UUID actor) {
		return repositorio.existeVisible(publicacion, actor)
				.flatMap(visible -> Mono.<T>error(visible
						? new ErrorApi(HttpStatus.FORBIDDEN, "prohibido", "Solo el autor puede modificar la publicación")
						: noEncontrada("La publicación no existe")));
	}

	/** Elimina el archivo de la imagen; una falla se registra y no se propaga. */
	private Mono<Void> eliminarImagen(String clave, UUID autor) {
		int corte = clave.indexOf('/');
		String ruta = corte < 1 ? "" : clave.substring(corte + 1);
		// Solo se elimina un archivo de la carpeta del propio autor, aunque la clave guardada diga otra cosa.
		if (!ruta.startsWith(autor + "/")) {
			registro.warn("Clave de imagen fuera de la carpeta del autor, no se elimina: {}", clave);
			return Mono.empty();
		}
		return storage.eliminar(clave.substring(0, corte), List.of(ruta))
				.onErrorResume(error -> {
					registro.warn("No se pudo eliminar el archivo {} de una publicación eliminada", clave);
					return Mono.empty();
				});
	}

	private static UUID procesamientoDe(String texto) {
		if (texto == null || !FORMATO_UUID.matcher(texto.strip()).matches()) {
			throw invalido("procesamientoId", "Indica el procesamiento que se publica");
		}
		return UUID.fromString(texto.strip());
	}

	/** El texto sin espacios exteriores, o {@code null} si no se envió; 422 si supera el máximo. */
	private static String textoValido(String texto) {
		if (texto == null) {
			return null;
		}
		String recortado = texto.strip();
		if (recortado.codePointCount(0, recortado.length()) > TEXTO_MAXIMO) {
			throw invalido("texto", "El texto admite hasta " + TEXTO_MAXIMO + " caracteres");
		}
		return recortado;
	}

	private static ErrorApi invalido(String campo, String detalle) {
		return new ErrorApi(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", detalle, campo);
	}

	private static ErrorApi noEncontrada(String detalle) {
		return new ErrorApi(HttpStatus.NOT_FOUND, "no_encontrado", detalle);
	}

	private static ErrorApi yaPublicado() {
		return new ErrorApi(HttpStatus.CONFLICT, "ya_publicado", "El procesamiento ya tiene una publicación");
	}

	private static ErrorApi noListo() {
		return new ErrorApi(HttpStatus.CONFLICT, "procesamiento_no_listo",
				"Solo se publica un procesamiento que terminó correctamente");
	}
}
