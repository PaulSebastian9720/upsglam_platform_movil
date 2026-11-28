package ups.psn.jcr.social;

/**
 * Punto único por el que pasan los cambios de me gusta y de comentarios. {@link SocialService} lo
 * invoca una sola vez por cada cambio, después de confirmarlo en la base de datos. La difusión en
 * tiempo real se conecta aquí con otra implementación.
 *
 * <p>La implementación no debe bloquear ni lanzar excepciones: un fallo al emitir nunca altera la
 * respuesta de la operación que ya se confirmó.
 */
public interface EmisorEventosSociales {

	void emitir(EventoSocial evento);
}
