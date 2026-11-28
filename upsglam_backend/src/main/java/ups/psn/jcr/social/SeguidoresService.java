package ups.psn.jcr.social;

import java.util.UUID;

import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.Cursor;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.comun.Identificadores;
import ups.psn.jcr.comun.Pagina;
import ups.psn.jcr.comun.Paginacion;
import ups.psn.jcr.perfiles.dto.PerfilRespuesta;
import ups.psn.jcr.procesamientos.ProcesamientosService;

/**
 * Reglas de seguir y dejar de seguir y de las listas de seguidores y seguidos (api.md §9). Las
 * respuestas usan el esquema {@code perfil} sin correo.
 */
@Service
public class SeguidoresService {

	/** Perfiles de una página cuando la aplicación no indica el límite. */
	public static final int LIMITE_PERFILES = 20;

	private final SeguidoresRepository repositorio;

	public SeguidoresService(SeguidoresRepository repositorio) {
		this.repositorio = repositorio;
	}

	/**
	 * Hace que el usuario siga a otro. Es idempotente.
	 *
	 * @throws ErrorApi 422 {@code campo_invalido} con campo {@code id} si es su propio identificador;
	 *         404 {@code no_encontrado} si el usuario no existe
	 */
	public Mono<PerfilRespuesta> seguir(UUID actor, String id) {
		return Mono.defer(() -> {
			UUID objetivo = objetivo(actor, id);
			return cambiar(repositorio.seguir(objetivo, actor));
		});
	}

	/**
	 * Hace que el usuario deje de seguir a otro. Es idempotente.
	 *
	 * @throws ErrorApi 422 {@code campo_invalido} con campo {@code id} si es su propio identificador;
	 *         404 {@code no_encontrado} si el usuario no existe
	 */
	public Mono<PerfilRespuesta> dejarDeSeguir(UUID actor, String id) {
		return Mono.defer(() -> {
			UUID objetivo = objetivo(actor, id);
			return cambiar(repositorio.dejarDeSeguir(objetivo, actor));
		});
	}

	/**
	 * Una página con quienes siguen al usuario del token. Solo se puede consultar la lista propia.
	 *
	 * @throws ErrorApi 403 {@code prohibido} si {@code id} es de otra cuenta; 404 {@code no_encontrado}
	 *         si no es un UUID; 422 {@code campo_invalido} si el límite o el cursor no son válidos
	 */
	public Mono<Pagina<PerfilRespuesta>> seguidores(UUID actor, String id, String limite, String cursor) {
		return Mono.defer(() -> {
			if (!actor.equals(Identificadores.recurso(id))) {
				return Mono.<Pagina<PerfilRespuesta>>error(new ErrorApi(HttpStatus.FORBIDDEN, "prohibido",
						"Solo puedes consultar tus propios seguidores"));
			}
			int cantidad = Paginacion.limite(limite, LIMITE_PERFILES);
			Cursor posicion = Paginacion.cursor(cursor);
			return pagina(repositorio.seguidores(actor, posicion, cantidad + 1), cantidad);
		});
	}

	/**
	 * Una página con los perfiles que sigue el usuario del token.
	 *
	 * @throws ErrorApi 422 {@code campo_invalido} si el límite o el cursor no son válidos
	 */
	public Mono<Pagina<PerfilRespuesta>> seguidos(UUID actor, String limite, String cursor) {
		return Mono.defer(() -> {
			int cantidad = Paginacion.limite(limite, LIMITE_PERFILES);
			Cursor posicion = Paginacion.cursor(cursor);
			return pagina(repositorio.seguidos(actor, posicion, cantidad + 1), cantidad);
		});
	}

	// Auxiliares ---------------------------------------------------------------------------------

	/** El identificador de la ruta como UUID; 404 si no lo es y 422 si es el del propio usuario. */
	private static UUID objetivo(UUID actor, String id) {
		UUID objetivo = Identificadores.recurso(id);
		if (objetivo.equals(actor)) {
			throw new ErrorApi(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido",
					"No puedes seguirte a ti mismo", "id");
		}
		return objetivo;
	}

	private static Mono<PerfilRespuesta> cambiar(Mono<FilaPerfilSocial> operacion) {
		// La operación continúa aunque la aplicación cierre la conexión.
		return ProcesamientosService.protegido(operacion
				// El usuario se eliminó entre la lectura y la escritura de la relación.
				.onErrorMap(DataIntegrityViolationException.class, e -> usuarioInexistente())
				.switchIfEmpty(Mono.error(SeguidoresService::usuarioInexistente))
				.map(SeguidoresService::aRespuesta));
	}

	private static Mono<Pagina<PerfilRespuesta>> pagina(Flux<FilaSeguimiento> filas,
			int cantidad) {
		// Se pidió una fila más que el límite para saber si quedan más sin una segunda consulta.
		return filas.collectList().map(consultadas -> {
			Pagina<FilaSeguimiento> pagina = Pagina.de(consultadas, cantidad,
					fila -> new Cursor(fila.creado(), fila.perfil().id()));
			return new Pagina<>(pagina.elementos().stream().map(fila -> aRespuesta(fila.perfil())).toList(),
					pagina.siguienteCursor(), pagina.hayMas());
		});
	}

	private static PerfilRespuesta aRespuesta(FilaPerfilSocial fila) {
		return new PerfilRespuesta(fila.id().toString(), fila.usuario(), fila.nombre(), null, fila.descripcion(),
				fila.avatarUrl(), fila.publicaciones(), fila.meGusta(), fila.seguidores(), fila.loSigo());
	}

	private static ErrorApi usuarioInexistente() {
		return new ErrorApi(HttpStatus.NOT_FOUND, "no_encontrado", "El usuario no existe");
	}
}
