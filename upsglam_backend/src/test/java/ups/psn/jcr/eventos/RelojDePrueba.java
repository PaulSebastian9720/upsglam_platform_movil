package ups.psn.jcr.eventos;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;

/** Reloj que solo avanza cuando la prueba lo indica. */
final class RelojDePrueba extends Clock {

	private Instant ahora = Instant.parse("2026-11-28T15:00:00Z");

	void avanzar(Duration tiempo) {
		ahora = ahora.plus(tiempo);
	}

	@Override
	public ZoneId getZone() {
		return ZoneOffset.UTC;
	}

	@Override
	public Clock withZone(ZoneId zona) {
		return this;
	}

	@Override
	public Instant instant() {
		return ahora;
	}
}
