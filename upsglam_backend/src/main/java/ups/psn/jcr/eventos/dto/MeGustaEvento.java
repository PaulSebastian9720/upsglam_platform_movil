package ups.psn.jcr.eventos.dto;

/** Datos del evento {@code me_gusta}. No incluye {@code meGustaMio}: depende de quien lo recibe. */
public record MeGustaEvento(String publicacionId, long meGusta) {
}
