package ups.psn.jcr.comun;

import java.io.ByteArrayOutputStream;

import org.springframework.core.io.buffer.DataBuffer;
import org.springframework.core.io.buffer.DataBufferUtils;
import org.springframework.http.HttpStatus;
import org.springframework.http.codec.multipart.FilePartEvent;
import org.springframework.http.codec.multipart.PartEvent;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;

/**
 * Lectura de archivos recibidos como {@code multipart/form-data}. Las partes se leen en flujo y
 * se reúnen en memoria con un límite de tamaño; ninguna parte se escribe en el disco.
 */
public final class Subidas {

	private Subidas() {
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
		return partes
				.collect(() -> new Lector(nombre, maximoBytes), Lector::agregar)
				.flatMap(Lector::resultado);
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

		Lector(String nombre, int maximo) {
			this.nombre = nombre;
			this.maximo = maximo;
		}

		void agregar(PartEvent evento) {
			DataBuffer contenido = evento.content();
			try {
				if (terminada || !nombre.equals(evento.name())) {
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

		Mono<byte[]> resultado() {
			if (!encontrada || !esArchivo) {
				return Mono.error(new ErrorApi(HttpStatus.BAD_REQUEST, "cuerpo_invalido",
						"Falta el archivo en la parte «" + nombre + "»"));
			}
			if (excedido) {
				return Mono.error(new ErrorApi(HttpStatus.CONTENT_TOO_LARGE, "archivo_muy_grande",
						"El archivo supera el tamaño permitido"));
			}
			return Mono.just(bytes.toByteArray());
		}
	}
}
