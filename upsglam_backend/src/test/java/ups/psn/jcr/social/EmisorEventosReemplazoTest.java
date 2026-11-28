package ups.psn.jcr.social;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;
import org.springframework.context.annotation.AnnotationConfigApplicationContext;
import ups.psn.jcr.eventos.EmisorEventosSse;
import ups.psn.jcr.eventos.EventosConfig;

/** El emisor SSE reemplaza al emisor por defecto sin duplicados ni {@code @Primary}. */
class EmisorEventosReemplazoTest {

	@Test
	void conLaDifusionSseElEmisorInyectadoEsElSse() {
		try (var contexto = new AnnotationConfigApplicationContext()) {
			contexto.register(EventosConfig.class, EmisorEventosSse.class, EmisorEventosSocialesNulo.class);
			contexto.refresh();
			assertThat(contexto.getBeansOfType(EmisorEventosSociales.class)).hasSize(2);
			assertThat(contexto.getBean(EmisorEventosSociales.class)).isInstanceOf(EmisorEventosSse.class);
		}
	}

	@Test
	void sinLaDifusionSseSigueElEmisorNulo() {
		try (var contexto = new AnnotationConfigApplicationContext()) {
			contexto.register(EmisorEventosSocialesNulo.class);
			contexto.refresh();
			assertThat(contexto.getBean(EmisorEventosSociales.class)).isInstanceOf(EmisorEventosSocialesNulo.class);
		}
	}
}
