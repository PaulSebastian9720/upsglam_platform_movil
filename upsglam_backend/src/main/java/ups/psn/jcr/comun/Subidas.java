package ups.psn.jcr.comun;

import java.io.ByteArrayOutputStream;
import java.util.LinkedHashMap;
import java.util.Map;

import org.springframework.core.io.buffer.DataBuffer;
import org.springframework.core.io.buffer.DataBufferUtils;
import org.springframework.http.HttpStatus;
import org.springframework.http.codec.multipart.FilePartEvent;
import org.springframework.http.codec.multipart.FormPartEvent;
import org.springframework.http.codec.multipart.PartEvent;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;

/**
 * Lectura de archivos recibidos como {@code multipart/form-data}. Las partes se leen en flujo y
 * se reúnen en memoria con un límite de tamaño; ninguna parte se escribe en el disco.
 */
public final class Subidas {

	/** Longitud máxima que se conserva de un campo de texto; un valor más largo no puede ser válido. */
	private static final int CAMPO_MAXIMO = 256;

	private Subidas() {
	}

	/**
	 * Un archivo y los campos de texto que lo acompañan.
	 *
	 * @param archivo contenido del archivo; {@code null} solo en la lectura de un archivo opcional
	 *                cuando la parte no llegó
	 * @param campos  campos de texto por nombre; si un nombre se repite, vale el primero
	 */
	public record Formulario(byte[] archivo, Map<String, String> campos) {
	}

	/**
	 * Reúne el contenido del archivo de la parte {@code nombre}. Las demás partes se descartan.
	 *
	 * <p>Siempre se consume el cuerpo completo, incluso cuando el archivo supera el límite: se
	 * dejan de guardar los bytes sobrantes, pero no se cancela la lectura. Cancelarla a la mitad
	 * hace que Reactor Netty libere dos veces los búferes que aún llegan, y obliga a cerrar la
	 * conexión con la persona todavía enviando, que entonces no llega a ver el 413.
	 *
	 * @param maximoBytes tamaño máximo admitido del archivo
	 * @throws ErrorApi 400 {@code cuerpo_invalido} si falta la parte o no es un archivo, y 413
	 *                  {@code archivo_muy_grande} si supera {@code maximoBytes}
	 */
	public static Mono<byte[]> leerArchivo(Flux<PartEvent> partes, String nombre, int maximoBytes) {
		return leerFormulario(partes, nombre, maximoBytes).map(Formulario::archivo);
	}

	/**
	 * Igual que {@link #leerArchivo}, pero conserva además los campos de texto del formulario, sea
	 * cual sea su orden respecto del archivo. Un campo con más de {@value #CAMPO_MAXIMO} caracteres
	 * se recorta, porque ningún valor admitido por la API es tan largo.
	 */
	public static Mono<Formulario> leerFormulario(Flux<PartEvent> partes, String nombre, int maximoBytes) {
		return leer(partes, nombre, maximoBytes, true);
	}

	/**
	 * Igual que {@link #leerFormulario}, pero la parte del archivo puede faltar: en ese caso el
	 * {@link Formulario#archivo() archivo} es {@code null}. Una parte con ese nombre que no es un
	 * archivo, o que supera el límite, sigue siendo un error.
	 */
	public static Mono<Formulario> leerFormularioConArchivoOpcional(Flux<PartEvent> partes, String nombre,
			int maximoBytes) {
		return leer(partes, nombre, maximoBytes, false);
	}

	private static Mono<Formulario> leer(Flux<PartEvent> partes, String nombre, int maximoBytes, boolean obligatorio) {
		return partes
				.collect(() -> new Lector(nombre, maximoBytes), Lector::agregar)
				.flatMap(lector -> lector.resultado(obligatorio));
	}

	/** Estado de una lectura: acumula los bytes de la primera parte con el nombre pedido. */
	private static final class Lector {

		private final String nombre;
		private final int maximo;
		private final ByteArrayOutputStream bytes = new ByteArrayOutputStream();
		private boolean encontrada;
		private boolean terminada;
		private boolean excedido;
		private boolean esArchivo = true;
		private final Map<String, String> campos = new LinkedHashMap<>();

		Lector(String nombre, int maximo) {
			this.nombre = nombre;
			this.maximo = maximo;
		}

		void agregar(PartEvent evento) {
			DataBuffer contenido = evento.content();
			try {
				if (!nombre.equals(evento.name())) {
					if (evento instanceof FormPartEvent campo && campo.name() != null) {
						String valor = campo.value();
						campos.putIfAbsent(campo.name(),
								valor.length() > CAMPO_MAXIMO ? valor.substring(0, CAMPO_MAXIMO) : valor);
					}
					return;
				}
				if (terminada) {
					return;
				}
				encontrada = true;
				if (!(evento instanceof FilePartEvent)) {
					esArchivo = false;
				} else if (!excedido) {
					int cantidad = contenido.readableByteCount();
					if ((long) bytes.size() + cantidad > maximo) {
						excedido = true;
						bytes.reset();
					} else {
						byte[] trozo = new byte[cantidad];
						contenido.read(trozo);
						bytes.writeBytes(trozo);
					}
				}
				if (evento.isLast()) {
					terminada = true;
				}
			} finally {
				DataBufferUtils.release(contenido);
			}
		}

		Mono<Formulario> resultado(boolean obligatorio) {
			if (!encontrada && !obligatorio) {
				return Mono.just(new Formulario(null, Map.copyOf(campos)));
			}
			if (!encontrada || !esArchivo) {
				return Mono.error(new ErrorApi(HttpStatus.BAD_REQUEST, "cuerpo_invalido",
						"Falta el archivo en la parte «" + nombre + "»"));
			}
			if (excedido) {
				return Mono.error(new ErrorApi(HttpStatus.CONTENT_TOO_LARGE, "archivo_muy_grande",
						"El archivo supera el tamaño permitido"));
			}
			return Mono.just(new Formulario(bytes.toByteArray(), Map.copyOf(campos)));
		}
	}
}
