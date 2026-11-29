package ups.psn.jcr.integracion;

import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.regex.Pattern;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import com.fasterxml.jackson.annotation.JsonProperty;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;
import org.springframework.web.reactive.function.client.WebClient;
import reactor.core.publisher.Mono;
import ups.psn.jcr.comun.ErrorApi;
import ups.psn.jcr.config.StoragePropiedades;

/**
 * Cliente de Supabase Storage. Es el único lugar donde se usa la clave secreta, que viaja en la
 * cabecera {@code apikey} y nunca se escribe en los registros ni en los mensajes de error.
 *
 * <p>Toda falla de Storage (estado 4xx o 5xx, servicio inaccesible o tiempo agotado) se traduce a
 * 502 {@code storage_no_disponible}; el cuerpo del error de Supabase no se lee ni se propaga.
 */
@Component
public class ClienteStorage {

	/** Vigencia de las URL firmadas, en segundos. */
	public static final int VIGENCIA_FIRMA_SEGUNDOS = 3600;

	private static final Logger registro = LoggerFactory.getLogger(ClienteStorage.class);
	private static final String API = "/storage/v1";
	private static final Pattern SEGURO = Pattern.compile("[A-Za-z0-9._/-]+");

	private final WebClient cliente;
	private final StoragePropiedades propiedades;
	private final String claveSecreta;

	public ClienteStorage(@Qualifier("clienteWebStorage") WebClient cliente, StoragePropiedades propiedades,
			@Value("${SUPABASE_SECRET_KEY}") String claveSecreta) {
		this.cliente = cliente;
		this.propiedades = propiedades;
		this.claveSecreta = claveSecreta;
	}

	/**
	 * Sube un archivo con {@code x-upsert: false}: si la ruta ya existe, Storage lo rechaza y no se
	 * sobrescribe nada.
	 */
	public Mono<Void> subir(String bucket, String ruta, MediaType tipo, byte[] contenido) {
		return Mono.defer(() -> cliente.post()
				.uri(API + "/object/" + objeto(bucket, ruta))
				.header("apikey", claveSecreta)
				.header("x-upsert", "false")
				.contentType(tipo)
				.bodyValue(contenido)
				.retrieve()
				.onStatus(estado -> estado.isError(), respuesta -> fallo("subir", respuesta.statusCode().value(), respuesta.releaseBody()))
				.toBodilessEntity()
				.then()
				.timeout(propiedades.tiempoRespuesta()))
				.onErrorMap(ClienteStorage::traducir)
				.doOnError(error -> registrarFalla("subir", bucket, error));
	}

	/**
	 * Descarga un archivo del bucket y lo entrega completo en memoria; el límite es el de la imagen
	 * más grande que admite el bucket (el de {@code StorageConfig}). Un archivo vacío o inexistente
	 * es una falla de Storage, igual que cualquier otro estado de error.
	 */
	public Mono<byte[]> descargar(String bucket, String ruta) {
		return Mono.defer(() -> cliente.get()
				.uri(API + "/object/" + objeto(bucket, ruta))
				.header("apikey", claveSecreta)
				.retrieve()
				.onStatus(estado -> estado.isError(), respuesta -> fallo("descargar", respuesta.statusCode().value(), respuesta.releaseBody()))
				.bodyToMono(byte[].class)
				.timeout(propiedades.tiempoRespuesta()))
				.switchIfEmpty(Mono.error(new ErrorApi(HttpStatus.BAD_GATEWAY, "storage_no_disponible",
						"Storage devolvió un archivo vacío")))
				.onErrorMap(ClienteStorage::traducir)
				.doOnError(error -> registrarFalla("descargar", bucket, error));
	}

	/** Genera una URL firmada con vigencia de {@value #VIGENCIA_FIRMA_SEGUNDOS} segundos. */
	public Mono<String> firmarUrl(String bucket, String ruta) {
		return Mono.defer(() -> cliente.post()
				.uri(API + "/object/sign/" + objeto(bucket, ruta))
				.header("apikey", claveSecreta)
				.bodyValue(Map.of("expiresIn", VIGENCIA_FIRMA_SEGUNDOS))
				.retrieve()
				.onStatus(estado -> estado.isError(), respuesta -> fallo("firmar", respuesta.statusCode().value(), respuesta.releaseBody()))
				.bodyToMono(RespuestaFirma.class)
				.timeout(propiedades.tiempoRespuesta()))
				.flatMap(respuesta -> respuesta.signedUrl() == null || respuesta.signedUrl().isBlank()
						? Mono.<String>error(new ErrorApi(HttpStatus.BAD_GATEWAY, "storage_no_disponible",
								"Storage no devolvió la URL firmada"))
						: Mono.just(propiedades.urlBase() + API
								+ (respuesta.signedUrl().startsWith("/") ? "" : "/") + respuesta.signedUrl()))
				.onErrorMap(ClienteStorage::traducir)
				.doOnError(error -> registrarFalla("firmar", bucket, error));
	}

	/** Elimina archivos del bucket. Una ruta que ya no existe no es un error para Storage. */
	public Mono<Void> eliminar(String bucket, List<String> rutas) {
		return Mono.defer(() -> {
			rutas.forEach(ruta -> objeto(bucket, ruta));
			return cliente.method(HttpMethod.DELETE)
					.uri(API + "/object/" + objeto(bucket, null))
					.header("apikey", claveSecreta)
					.bodyValue(Map.of("prefixes", rutas))
					.retrieve()
					.onStatus(estado -> estado.isError(), respuesta -> fallo("eliminar", respuesta.statusCode().value(),
							respuesta.releaseBody()))
					.toBodilessEntity()
					.then()
					.timeout(propiedades.tiempoRespuesta());
		})
				.onErrorMap(ClienteStorage::traducir)
				.doOnError(error -> registrarFalla("eliminar", bucket, error));
	}

	/** URL pública de un archivo de un bucket público; no consulta a Storage. */
	public String urlPublica(String bucket, String ruta) {
		return propiedades.urlBase() + API + "/object/public/" + objeto(bucket, ruta);
	}

	/**
	 * Ruta dentro del bucket de una URL pública, o vacío si la URL no pertenece a este proyecto y a
	 * este bucket. Sirve para eliminar un archivo anterior a partir de la URL guardada.
	 */
	public Optional<String> rutaDeUrlPublica(String bucket, String url) {
		String prefijo = propiedades.urlBase() + API + "/object/public/" + bucket + "/";
		if (url == null || !url.startsWith(prefijo)) {
			return Optional.empty();
		}
		String ruta = url.substring(prefijo.length());
		return SEGURO.matcher(ruta).matches() && !ruta.contains("..") ? Optional.of(ruta) : Optional.empty();
	}

	/** {@code bucket/ruta}, tras comprobar que no contienen caracteres que alteren la dirección. */
	private static String objeto(String bucket, String ruta) {
		if (!SEGURO.matcher(bucket).matches() || bucket.contains("/")) {
			throw new IllegalArgumentException("Bucket no válido");
		}
		if (ruta == null) {
			return bucket;
		}
		if (!SEGURO.matcher(ruta).matches() || ruta.contains("..") || ruta.startsWith("/")) {
			throw new IllegalArgumentException("Ruta de archivo no válida");
		}
		return bucket + "/" + ruta;
	}

	private static Mono<Throwable> fallo(String operacion, int estado, Mono<Void> liberar) {
		return liberar.then(Mono.error(new ErrorApi(HttpStatus.BAD_GATEWAY, "storage_no_disponible",
				"Storage rechazó la operación (" + operacion + ", estado " + estado + ")")));
	}

	private static Throwable traducir(Throwable error) {
		if (error instanceof ErrorApi || error instanceof IllegalArgumentException) {
			return error;
		}
		return new ErrorApi(HttpStatus.BAD_GATEWAY, "storage_no_disponible", "Storage no está disponible");
	}

	/** Registra la operación y el tipo de falla, sin cuerpos de respuesta ni credenciales. */
	private static void registrarFalla(String operacion, String bucket, Throwable error) {
		registro.warn("Storage {} en {} falló: {}", operacion, bucket, error instanceof ErrorApi
				? error.getMessage() : error.getClass().getSimpleName());
	}

	@JsonIgnoreProperties(ignoreUnknown = true)
	record RespuestaFirma(@JsonProperty("signedURL") String signedUrl) {
	}
}
