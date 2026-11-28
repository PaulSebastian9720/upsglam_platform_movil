package ups.psn.jcr.social;

import org.springframework.context.annotation.Fallback;
import org.springframework.stereotype.Component;

/**
 * Emisor por defecto: descarta los eventos mientras no exista un flujo de difusión que los reciba.
 * Está marcado como {@link Fallback}: si otro componente implementa {@link EmisorEventosSociales},
 * Spring inyecta ese y no este, sin necesidad de eliminar esta clase ni de usar {@code @Primary}.
 */
@Component
@Fallback
class EmisorEventosSocialesNulo implements EmisorEventosSociales {

	@Override
	public void emitir(EventoSocial evento) {
		// Sin suscriptores no hay nada que difundir.
	}
}
