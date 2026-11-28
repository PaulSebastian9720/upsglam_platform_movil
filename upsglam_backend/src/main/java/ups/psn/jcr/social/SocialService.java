package ups.psn.jcr.social;

import java.time.temporal.ChronoUnit;
import java.util.UUID;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.Cursor;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.comun.Identificadores;
import ups.psn.jcr.comun.Pagina;
import ups.psn.jcr.comun.Paginacion;
import ups.psn.jcr.procesamientos.ProcesamientosService;
import ups.psn.jcr.publicaciones.dto.AutorRespuesta;
import ups.psn.jcr.social.dto.ComentarioRespuesta;
import ups.psn.jcr.social.dto.CrearComentarioPeticion;
import ups.psn.jcr.social.dto.MeGustaRespuesta;

/**
 * Reglas de los me gusta y los comentarios (api.md §8). Toda operación incluye la visibilidad de la
 * publicación en su sentencia: una publicación privada ajena es indistinguible de una inexistente y
 * responde 404. Después de confirmar cada cambio en la base, {@link #emitir(EventoSocial)} lo
 * entrega al {@link EmisorEventosSociales}, que es el único punto de salida de los eventos.
 */
@Service
public class SocialService {

	/** Comentarios de una página cuando la aplicación no indica el límite. */
	public static final int LIMITE_COMENTARIOS = 20;

	/** Longitud máxima del comentario, en caracteres Unicode, igual que la restricción de la tabla. */
	static final int TEXTO_MAXIMO = 300;

	private static final Logger registro = LoggerFactory.getLogger(SocialService.class);

	private final SocialRepository repositorio;
	private final EmisorEventosSociales emisor;

	public SocialService(SocialRepository repositorio, EmisorEventosSociales emisor) {
		this.repositorio = repositorio;
		this.emisor = emisor;
	}

	/**
	 * Da el me gusta del usuario a una publicación visible. Es idempotente.
	 *
	 * @throws ErrorApi 404 {@code no_encontrado} si la publicación no existe o no es visible
	 */
	public Mono<MeGustaRespuesta> darMeGusta(UUID actor, String id) {
		return Mono.defer(() -> {
			UUID publicacion = Identificadores.recurso(id);
			return cambiarMeGusta(repositorio.darMeGusta(publicacion, actor), publicacion, true);
		});
	}

	/**
	 * Quita el me gusta del usuario a una publicación visible. Es idempotente.
	 *
	 * @throws ErrorApi 404 {@code no_encontrado} si la publicación no existe o no es visible
	 */
	public Mono<MeGustaRespuesta> quitarMeGusta(UUID actor, String id) {
		return Mono.defer(() -> {
			UUID publicacion = Identificadores.recurso(id);
			return cambiarMeGusta(repositorio.quitarMeGusta(publicacion, actor), publicacion, false);
		});
	}

	/**
	 * Una página de comentarios, del más antiguo al más nuevo.
	 *
	 * @throws ErrorApi 422 {@code campo_invalido} si el límite o el cursor no son válidos; 404
	 *         {@code no_encontrado} si la publicación no existe o no es visible
	 */
	public Mono<Pagina<ComentarioRespuesta>> comentarios(UUID actor, String id, String limite, String cursor) {
		return Mono.defer(() -> {
			UUID publicacion = Identificadores.recurso(id);
			int cantidad = Paginacion.limite(limite, LIMITE_COMENTARIOS);
			Cursor posicion = Paginacion.cursor(cursor);
			// Se pide una fila más que el límite para saber si quedan más sin una segunda consulta.
			return repositorio.comentarios(publicacion, actor, posicion, cantidad + 1).collectList()
					.flatMap(filas -> {
						Pagina<FilaComentario> pagina = Pagina.de(filas, cantidad,
								fila -> new Cursor(fila.creado(), fila.id()));
						Pagina<ComentarioRespuesta> respuesta = new Pagina<>(
								pagina.elementos().stream().map(SocialService::aRespuesta).toList(),
								pagina.siguienteCursor(), pagina.hayMas());
						// Una página vacía puede ser una lista sin comentarios o una publicación no visible.
						return filas.isEmpty()
								? repositorio.existeVisible(publicacion, actor).flatMap(existe -> existe
										? Mono.just(respuesta)
										: Mono.<Pagina<ComentarioRespuesta>>error(publicacionInexistente()))
								: Mono.just(respuesta);
					});
		});
	}

	/**
	 * Agrega un comentario del usuario a una publicación visible. El texto se recorta y debe tener
	 * entre 1 y 300 caracteres.
	 *
	 * @throws ErrorApi 422 {@code campo_invalido} si el texto no es válido; 404 {@code no_encontrado}
	 *         si la publicación no existe o no es visible
	 */
	public Mono<ComentarioRespuesta> comentar(UUID actor, String id, CrearComentarioPeticion peticion) {
		return Mono.defer(() -> {
			UUID publicacion = Identificadores.recurso(id);
			String texto = textoValido(peticion.texto());
			// La operación y su evento continúan aunque la aplicación cierre la conexión.
			return ProcesamientosService.protegido(repositorio.comentar(publicacion, actor, texto)
					// La publicación se eliminó entre la comprobación de visibilidad y la inserción.
					.onErrorMap(DataIntegrityViolationException.class, e -> publicacionInexistente())
					.switchIfEmpty(Mono.error(SocialService::publicacionInexistente))
					.flatMap(resultado -> {
						ComentarioRespuesta comentario = aRespuesta(resultado.comentario());
						return totalComentarios(resultado.publicacionId())
								.doOnNext(total -> emitir(new EventoSocial.ComentarioCreado(resultado.publicacionId(),
										resultado.autorPublicacion(), resultado.privada(), total, comentario)))
								.then(Mono.just(comentario));
					}));
		});
	}

	/**
	 * Elimina un comentario. Pueden hacerlo su autor y el autor de la publicación.
	 *
	 * @throws ErrorApi 403 {@code prohibido} si el comentario es visible pero ajeno; 404
	 *         {@code no_encontrado} si no existe o su publicación no es visible
	 */
	public Mono<Void> eliminarComentario(UUID actor, String id) {
		return Mono.defer(() -> {
			UUID comentario = Identificadores.recurso(id);
			// La operación y su evento continúan aunque la aplicación cierre la conexión.
			return ProcesamientosService.protegido(repositorio.eliminarComentario(comentario, actor)
					.flatMap(resultado -> {
						if (!resultado.visible()) {
							return Mono.<Void>error(comentarioInexistente());
						}
						if (!resultado.autorizado()) {
							return Mono.<Void>error(new ErrorApi(HttpStatus.FORBIDDEN, "prohibido",
									"Solo el autor del comentario o de la publicación puede eliminarlo"));
						}
						if (!resultado.eliminado()) {
							// Otra solicitud lo eliminó antes: para quien llega después ya no existe.
							return Mono.<Void>error(comentarioInexistente());
						}
						return totalComentarios(resultado.publicacionId())
								.doOnNext(total -> emitir(new EventoSocial.ComentarioEliminado(resultado.publicacionId(),
										resultado.autorPublicacion(), resultado.privada(), total, comentario)))
								.then();
					}));
		});
	}

	// Auxiliares ---------------------------------------------------------------------------------

	private Mono<MeGustaRespuesta> cambiarMeGusta(Mono<ResultadoMeGusta> operacion, UUID publicacion,
			boolean meGustaMio) {
		// La operación y su evento continúan aunque la aplicación cierre la conexión.
		return ProcesamientosService.protegido(operacion
				// La publicación se eliminó entre la comprobación de visibilidad y la inserción.
				.onErrorMap(DataIntegrityViolationException.class, e -> publicacionInexistente())
				.switchIfEmpty(Mono.error(SocialService::publicacionInexistente))
				.map(resultado -> {
					if (resultado.cambio()) {
						emitir(new EventoSocial.MeGustaCambiado(publicacion, resultado.autorPublicacion(),
								resultado.privada(), resultado.meGusta()));
					}
					return new MeGustaRespuesta(publicacion.toString(), resultado.meGusta(), meGustaMio);
				}));
	}

	/**
	 * Total de comentarios de la publicación, consultado después de confirmar el cambio para que el
	 * evento lo incluya junto con los cambios simultáneos ya confirmados. Si la consulta falla, el
	 * evento no se emite y la operación, que ya se confirmó, no cambia su respuesta.
	 */
	private Mono<Long> totalComentarios(UUID publicacion) {
		return repositorio.contarComentarios(publicacion).onErrorResume(error -> {
			registro.warn("No se pudo contar los comentarios de la publicación {}", publicacion);
			return Mono.empty();
		});
	}

	/**
	 * Único punto de salida de los eventos. Se llama después de confirmar el cambio en la base de
	 * datos; un fallo del emisor se registra y no altera la respuesta de la operación.
	 */
	private void emitir(EventoSocial evento) {
		try {
			emisor.emitir(evento);
		}
		catch (RuntimeException e) {
			registro.warn("No se pudo emitir el evento {} de la publicación {}", evento.getClass().getSimpleName(),
					evento.publicacionId());
		}
	}

	private static ComentarioRespuesta aRespuesta(FilaComentario fila) {
		return new ComentarioRespuesta(fila.id().toString(),
				new AutorRespuesta(fila.autorId().toString(), fila.autorUsuario(), fila.autorAvatarUrl()),
				fila.texto(), fila.creado().truncatedTo(ChronoUnit.SECONDS));
	}

	/** El texto sin espacios exteriores; 422 si falta, queda vacío o supera el máximo. */
	private static String textoValido(String texto) {
		if (texto == null) {
			throw invalido("Escribe el comentario");
		}
		String recortado = texto.strip();
		// Un comentario solo de espacios, incluidos los que Java no considera blancos (como el espacio
		// de no separación), no tiene contenido que mostrar.
		if (recortado.codePoints().allMatch(c -> Character.isWhitespace(c) || Character.isSpaceChar(c))) {
			throw invalido("El comentario no puede estar vacío");
		}
		if (recortado.codePointCount(0, recortado.length()) > TEXTO_MAXIMO) {
			throw invalido("El comentario admite hasta " + TEXTO_MAXIMO + " caracteres");
		}
		// PostgreSQL no admite el carácter nulo en un texto.
		if (recortado.indexOf('\u0000') >= 0) {
			throw invalido("El comentario contiene un carácter no admitido");
		}
		return recortado;
	}

	private static ErrorApi invalido(String detalle) {
		return new ErrorApi(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", detalle, "texto");
	}

	private static ErrorApi publicacionInexistente() {
		return new ErrorApi(HttpStatus.NOT_FOUND, "no_encontrado", "La publicación no existe");
	}

	private static ErrorApi comentarioInexistente() {
		return new ErrorApi(HttpStatus.NOT_FOUND, "no_encontrado", "El comentario no existe");
	}
}
