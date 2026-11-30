package ups.psn.jcr.social;

import java.util.UUID;

import ups.psn.jcr.social.dto.ComentarioRespuesta;

/**
 * Cambio de me gusta o de comentarios, o publicación nueva, ya confirmado en la base de datos. Cada evento incluye el autor
 * de la publicación y si es privada, de modo que quien lo difunda pueda decidir qué usuarios deben
 * recibirlo sin consultar de nuevo la base: una publicación privada solo interesa a su autor.
 */
public sealed interface EventoSocial {

	UUID publicacionId();

	UUID autorPublicacion();

	boolean privada();

	/** El total de me gusta de la publicación cambió. */
	record MeGustaCambiado(UUID publicacionId, UUID autorPublicacion, boolean privada, long meGusta)
			implements EventoSocial {
	}

	/** Se agregó un comentario; {@code comentarios} es el total después de agregarlo. */
	record ComentarioCreado(UUID publicacionId, UUID autorPublicacion, boolean privada, long comentarios,
			ComentarioRespuesta comentario) implements EventoSocial {
	}

	/**
	 * Se creó una publicación. Solo se emite si es pública y no se entrega a su propio autor, que ya la
	 * conoce por la respuesta de la creación.
	 */
	record PublicacionCreada(UUID publicacionId, UUID autorPublicacion, boolean privada) implements EventoSocial {
	}

	/** Se eliminó un comentario; {@code comentarios} es el total después de eliminarlo. */
	record ComentarioEliminado(UUID publicacionId, UUID autorPublicacion, boolean privada, long comentarios,
			UUID comentarioId) implements EventoSocial {
	}
}
