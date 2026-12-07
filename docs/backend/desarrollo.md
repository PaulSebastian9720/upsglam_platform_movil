# Desarrollo del backend

Esta página es para quien modifica el código de `upsglam_backend/`: cómo compilarlo, ejecutarlo y
probarlo, cómo está organizado y qué convenciones sigue. El flujo de un procesamiento, la
concurrencia y los eventos en tiempo real están en [arquitectura.md](arquitectura.md). Las variables
de entorno y las propiedades de `application.yaml` están en [configuracion.md](configuracion.md).

## Compilar, ejecutar y probar

Se necesita JDK 21 (`java.version` en el [pom.xml](../../upsglam_backend/pom.xml)). No hace falta
instalar Maven: el proyecto incluye el Maven Wrapper. Los comandos se ejecutan desde
`upsglam_backend/`. En Windows, use Git Bash (`./mvnw`) o PowerShell (`.\mvnw.cmd`).

| Tarea | Comando | Notas |
|---|---|---|
| Compilar | `./mvnw compile` | Compila el código principal, sin pruebas |
| Ejecutar en local | `./mvnw spring-boot:run` | Necesita las variables de Supabase y de la base. Ver [Ejecución local sin contenedores](configuracion.md#ejecución-local-sin-contenedores) |
| Probar | `./mvnw verify` | Ejecuta todas las pruebas |
| Empaquetar sin pruebas | `./mvnw -DskipTests package` | Es lo que hace el [Dockerfile](../../upsglam_backend/Dockerfile) |

Las pruebas usan el perfil `test`. El archivo
[application.properties](../../upsglam_backend/src/test/resources/application.properties) lo activa,
y [application-test.yaml](../../upsglam_backend/src/test/resources/application-test.yaml) sustituye
la base de datos, el emisor de los tokens y la clave de Storage por valores ficticios. Según el
comentario de ese archivo, las pruebas no dependen de Supabase ni de otros servicios. Detalle en
[Pruebas](configuracion.md#pruebas).

## Estructura del código

```
upsglam_backend/
├── src/main/java/ups/psn/jcr/
│   ├── UpsglamBackendApplication.java
│   ├── comun/          errores, paginación por cursor y validación de subidas
│   ├── config/         seguridad, WebClient, Storage y propiedades (records)
│   ├── eventos/        difusión en tiempo real (SSE)
│   ├── integracion/    ClienteStorage y ClienteGpu
│   ├── perfiles/       perfil propio, perfiles ajenos y avatar
│   ├── procesamientos/ filtros, procesamiento de fotos, historial y métricas
│   ├── publicaciones/  publicaciones e Inicio
│   ├── salud/          estado de la base de datos y de la GPU
│   └── social/         me gusta, comentarios y seguidores
├── src/main/resources/application.yaml
├── src/test/java/ups/psn/jcr/    los mismos paquetes que src/main
└── src/test/resources/           application.properties y application-test.yaml
```

Lo que hace cada paquete y cada capa está en [arquitectura.md](arquitectura.md#paquetes).

## Cómo se organiza un recurso

Cada recurso es un paquete `ups.psn.jcr.<recurso>`. `perfiles` es el ejemplo de referencia:

| Clase | Archivo | Función |
|---|---|---|
| `PerfilesController` | [PerfilesController.java](../../upsglam_backend/src/main/java/ups/psn/jcr/perfiles/PerfilesController.java) | Define las rutas y delega |
| `PerfilesService` | [PerfilesService.java](../../upsglam_backend/src/main/java/ups/psn/jcr/perfiles/PerfilesService.java) | Valida, aplica la lógica de negocio y decide qué puede ver o modificar cada usuario |
| `PerfilesRepository` | [PerfilesRepository.java](../../upsglam_backend/src/main/java/ups/psn/jcr/perfiles/PerfilesRepository.java) | Ejecuta el SQL con `DatabaseClient` |
| `FilaPerfil` | [FilaPerfil.java](../../upsglam_backend/src/main/java/ups/psn/jcr/perfiles/FilaPerfil.java) | Fila de la base. No sale del paquete |
| `dto/` | [perfiles/dto/](../../upsglam_backend/src/main/java/ups/psn/jcr/perfiles/dto/) | `record` de entrada (`...Peticion`) y de salida (`...Respuesta`) |

Dos consecuencias para el código nuevo. El controlador nunca devuelve una fila: siempre convierte
a un `dto`. Y solo el servicio llama al repositorio y a `integracion/`.

## Dónde va una clase nueva

| Qué se agrega | Dónde |
|---|---|
| Un recurso nuevo | Un paquete `ups.psn.jcr.<recurso>` con `Controller`, `Service`, `Repository` y `dto/` |
| Un cliente de un servicio externo | `integracion/` |
| Un bean o una configuración de Spring | `config/` |
| Una propiedad `upsglam.*` | Un `record` en `config/`, o en el paquete que la usa, como [FiltrosPropiedades](../../upsglam_backend/src/main/java/ups/psn/jcr/procesamientos/FiltrosPropiedades.java) |
| Un error que comparten varios recursos | `comun/` |
| Una prueba | El mismo paquete bajo `src/test/java/ups/psn/jcr/` |

## Inyección por constructor

Las dependencias se reciben por el constructor y se guardan en campos `private final`. El código de
producción no usa `@Autowired`:

```java
@RestController
public class PerfilesController {

    private final PerfilesService servicio;

    public PerfilesController(PerfilesService servicio) {
        this.servicio = servicio;
    }
}
```

Las pruebas sí usan `@Autowired` y `@MockitoBean` en sus campos.

## Nombres

- Paquetes en minúscula y sin acentos: `perfiles`, `procesamientos`.
- Clases y métodos en español: `PerfilesService`, `cambiarAvatar`, `perfilPropio`.
- Sufijos fijos según la función: `Controller`, `Service`, `Repository`, `Cliente`, `Propiedades`,
  y `Peticion` y `Respuesta` para los `dto`.
- El logger se llama `registro`.
- Los campos JSON también van en español: `estado`, `baseDeDatos`, `gpu`. Ver
  [SaludRespuesta](../../upsglam_backend/src/main/java/ups/psn/jcr/salud/dto/SaludRespuesta.java).
- Las constantes van en `MAYUSCULAS_CON_GUIONES_BAJOS`.

## Errores

Un servicio falla lanzando `ErrorApi`, que lleva el estado HTTP, el `codigo` estable y, si hace
falta, el campo afectado:

```java
throw new ErrorApi(HttpStatus.NOT_FOUND, "no_encontrado", "El perfil no existe");
throw new ErrorApi(HttpStatus.UNPROCESSABLE_CONTENT, "campo_invalido", "El cursor no es válido", "cursor");
```

El camino de un error:

1. [ManejadorErrores](../../upsglam_backend/src/main/java/ups/psn/jcr/comun/ManejadorErrores.java)
   es el `WebExceptionHandler` de mayor prioridad (`@Order(-2)`). Traduce cada excepción a un estado
   y a un `codigo`.
2. [EscritorProblemas](../../upsglam_backend/src/main/java/ups/psn/jcr/comun/EscritorProblemas.java)
   escribe la respuesta `application/problem+json` (RFC 9457, `ProblemDetail`) con `codigo`, `campo`
   y los campos adicionales de `ErrorApi.adicionales()`.

Las excepciones que no son `ErrorApi` se traducen así:

| Excepción | Respuesta |
|---|---|
| Datos que no pasan la validación | `422 campo_invalido` |
| Petición mal formada o cuerpo que no se puede leer | `400 cuerpo_invalido` |
| Archivo que supera el límite | `413 archivo_muy_grande` |
| Cualquier otra excepción | `500 error_interno`, sin detalle en la respuesta |

Un `ErrorApi` con estado 5xx se registra como `WARN`, sin traza de pila, porque es una falla
prevista, como una GPU que no responde. El resto de las fallas 5xx se registran como `ERROR` con la
traza.

## Propiedades con records

Cada grupo de propiedades `upsglam.*` es un `record` con `@ConfigurationProperties`. La clase
`@Configuration` que lo usa lo registra:

```java
@Configuration
@EnableConfigurationProperties(GpuPropiedades.class)
public class GpuConfig { /* ... */ }
```

```java
@ConfigurationProperties(prefix = "upsglam.gpu")
public record GpuPropiedades(String url, Duration tiempoConexion, /* ... */) {
}
```

Los valores de `Duration` y `DataSize` se escriben en el YAML con unidad (`5s`, `25MB`). Los
valores actuales están en [configuracion.md](configuracion.md#propiedades-de-applicationyaml).

## Pruebas

| Tipo | Ejemplo | Herramientas |
|---|---|---|
| Unitaria de servicio o de clase | [PerfilesServiceTest](../../upsglam_backend/src/test/java/ups/psn/jcr/perfiles/PerfilesServiceTest.java) | JUnit 5, Mockito, AssertJ |
| Flujo reactivo | [EmisorEventosSseTest](../../upsglam_backend/src/test/java/ups/psn/jcr/eventos/EmisorEventosSseTest.java) | `StepVerifier` de reactor-test |
| Controlador | [PerfilesControllerTest](../../upsglam_backend/src/test/java/ups/psn/jcr/perfiles/PerfilesControllerTest.java) | `@WebFluxTest`, `WebTestClient`, `mockJwt()` |
| Aplicación completa | [ConfiguracionTest](../../upsglam_backend/src/test/java/ups/psn/jcr/config/ConfiguracionTest.java) | `@SpringBootTest` |
| Servidor HTTP real | [AvatarServidorRealTest](../../upsglam_backend/src/test/java/ups/psn/jcr/perfiles/AvatarServidorRealTest.java) | `@SpringBootTest(webEnvironment = RANDOM_PORT)` |

Un controlador se prueba con el contexto mínimo de WebFlux y con el seguro real del proyecto:

```java
@WebFluxTest(PerfilesController.class)
@Import({ SeguridadConfig.class, EscritorProblemas.class, ManejadorErrores.class, JacksonConfig.class })
class PerfilesControllerTest {

    @Autowired
    WebTestClient cliente;

    @MockitoBean
    ReactiveJwtDecoder decodificador;
}
```

- `mockJwt()` simula un token ya validado, así que las pruebas de controlador no necesitan Supabase.
  Las comprobaciones del token están en [SeguridadRutasTest](../../upsglam_backend/src/test/java/ups/psn/jcr/comun/SeguridadRutasTest.java)
  y [ValidadorAudienciaTest](../../upsglam_backend/src/test/java/ups/psn/jcr/config/ValidadorAudienciaTest.java).
- [RutaPruebaController](../../upsglam_backend/src/test/java/ups/psn/jcr/comun/RutaPruebaController.java)
  existe solo en las pruebas. Sirve para comprobar la seguridad y los errores sin depender de un
  recurso real.
- Los clientes de `integracion/` se prueban contra un servidor HTTP local de la JDK
  (`com.sun.net.httpserver.HttpServer`), como en
  [ClienteStorageTest](../../upsglam_backend/src/test/java/ups/psn/jcr/integracion/ClienteStorageTest.java).
- Los nombres de las pruebas describen el comportamiento en español, en camelCase, por ejemplo
  `fechaInvalidaProduce422`. Las variantes de un mismo caso van en pruebas parametrizadas
  (`@ParameterizedTest`).
