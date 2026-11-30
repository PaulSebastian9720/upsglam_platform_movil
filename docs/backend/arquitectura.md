# Arquitectura del backend

**Estado:** parcialmente implementado. Existen los paquetes `config/`, `comun/`, `salud/`,
`perfiles/`, `procesamientos/` e `integracion/` (seguridad JWT, errores `ProblemDetail`,
paginación por cursor, `GET /salud` con el estado de la base de datos y del servicio de GPU, el
cliente del servicio de GPU, el cliente de Supabase Storage, los perfiles con el cambio de avatar,
el catálogo de filtros con `GET /filtros`, el flujo completo de `POST /procesamientos` y el
historial con su detalle, su agrupamiento por foto, sus métricas y la eliminación); el resto de los paquetes **no están
implementados** y este documento define la estructura que deben seguir.

## 1. Propósito y alcance

El backend es el integrador de UPSGlam. Coordina la aplicación móvil, Supabase (PostgreSQL,
Storage y la validación de los tokens de Auth) y el servicio de filtros en GPU. Es la única
pieza que conoce las credenciales de servidor y la única que se comunica con el servicio de
GPU.

```
 Aplicación Flutter ──HTTPS/JSON──▶ Backend WebFlux ──R2DBC──▶ PostgreSQL (Supabase)
        │                             │  │
        │                             │  └──WebClient──▶ Supabase Storage
        │                             └──WebClient (red de Compose)──▶ Servicio de GPU
        └──Supabase Auth (registro, sesión) y descarga de imágenes con URL firmada
```

Ante una contradicción entre fuentes, el orden de prioridad es el siguiente:

1. El enunciado del proyecto y su rúbrica.
2. [Base de datos y Supabase](../base_de_datos/supabase.md).
3. Los documentos de esta carpeta.
4. Las reglas del frontend (`docs/frontend/reglas/`).

## 2. Tecnologías

| Componente | Versión | Uso |
|---|---|---|
| Java | 21 | Lenguaje y entorno de ejecución |
| Spring Boot | 4.2 (Spring Framework 7, Spring Security 7, Jackson 3) | Base de la aplicación |
| Spring WebFlux | La de Spring Boot | Servidor HTTP no bloqueante sobre Reactor Netty |
| Spring Data R2DBC y `r2dbc-postgresql` | La de Spring Boot | Acceso reactivo a PostgreSQL |
| Spring Security, servidor de recursos OAuth2 | La de Spring Boot | Validación de los tokens de Supabase Auth |
| `WebClient` | La de Spring Boot | Llamadas a Supabase Storage y al servicio de GPU |

## 3. Paquetes y capas

Paquete raíz `ups.psn.jcr`, con un paquete por recurso:

```
ups.psn.jcr
  config/          seguridad, WebClient y propiedades (@ConfigurationProperties con records)
  comun/           errores, paginación por cursor y utilidades
  salud/           estado de la base de datos y del servicio de GPU
  perfiles/        perfil propio, perfiles ajenos y disponibilidad de usuario
  procesamientos/  filtros, solicitudes al servicio de GPU, historial y métricas
  publicaciones/   publicaciones e Inicio
  social/          me gusta, comentarios y seguidores
  eventos/         difusión en tiempo real (SSE)
  integracion/     clientes de Supabase Storage y del servicio de GPU
```

Cada recurso se organiza en capas con dependencias en un solo sentido:

| Capa | Responsabilidad | No hace |
|---|---|---|
| `…Controller` | Define la ruta, lee el usuario del token, valida el formato de la entrada y devuelve el DTO | Reglas de negocio ni acceso a datos |
| `…Service` | Reglas de negocio, propiedad de los datos y coordinación de pasos | Conocer HTTP |
| `…Repository` | Consultas R2DBC (`DatabaseClient` o `R2dbcRepository`) | Reglas de negocio |
| `dto/` | Records de entrada y salida con los nombres de la regla 08 | Lógica |
| `integracion/` | Clientes HTTP externos con tiempos de espera y traducción de errores | Decidir qué se responde a la aplicación |

- Las dependencias se inyectan por constructor.
- Una fila de la base nunca se devuelve directamente: se transforma en un DTO.
- Los nombres de clases, métodos y campos están en español, como el resto del proyecto.

## 4. Flujo de un procesamiento

`POST /procesamientos` ([api.md §6.2](api.md)) es la operación central y combina las tres
integraciones:

1. **Recepción.** WebFlux lee las partes del formulario como flujo de `PartEvent`, con la parte
   `imagen` en memoria y un límite de 25 MB, sin archivos temporales en disco. Se inicia la
   medición de `ms_total_api`.
2. **Validación previa.** El servicio identifica el formato por los bytes iniciales y comprueba
   el filtro y sus parámetros con el catálogo de [api.md §6.1](api.md). Una entrada inválida se
   responde sin registrar nada ni acceder a Storage.
3. **Registro.** Se inserta la fila de `procesamientos` en estado `aplicando`, con el filtro,
   los parámetros pedidos y la clave `originales/{usuario_id}/{procesamiento_id}.{ext}`.
4. **Original.** Se sube la imagen a Storage sin sobrescritura.
5. **GPU.** Se envía la imagen al servicio por `http://gpu:8000/api/procesar` (multipart). Se
   comprueba que la respuesta traiga el tamaño, el tiempo total y al menos un kernel con su
   bloque y su grid; si falta algo, se trata como una respuesta incompleta (502
   `error_procesamiento`). El `id` de la respuesta se guarda en `gpu_solicitud_id` para
   cruzarlo con los registros del servicio.
6. **Resultado.** Se descarga `GET /api/resultados/{id}` del servicio, se comprueba que sea un
   JPEG y se sube a `resultados/{usuario_id}/{procesamiento_id}.jpg`.
7. **URL firmadas.** Se generan las URL firmadas del original y del resultado antes de modificar
   la base de datos, de modo que una falla de Storage deja el procesamiento en `fallo` y no en
   `lista`.
8. **Persistencia.** En una transacción R2DBC (`TransactionalOperator`) el procesamiento pasa a
   `lista` con sus parámetros aplicados, `gpu_solicitud_id`, ancho, alto, resultado y fecha de
   fin; se insertan una fila de `kernels_lanzados` por kernel, en el orden del servicio, y por
   último `metricas_gpu` con `ms_total_api`, medido en ese momento. Si cualquier paso falla, no
   queda ninguno de los anteriores.
9. **Respuesta.** Se responde 201 con las URL ya generadas.

**Fallos.** Si el servicio de GPU responde con error, el procesamiento pasa a `fallo` con
`error_codigo` y `error_detalle` del servicio y no se registran métricas, porque los kernels no
llegaron a lanzarse. La fila conserva en `gpu_solicitud_id` el identificador con el que el
servicio registró la solicitud rechazada (la cabecera `X-Request-Id` de su respuesta y, si falta,
el `id` de su cuerpo), de modo que el fallo se cruza con la línea del registro del servicio que
lo informa. Si el servicio no llegó a responder (conexión rechazada, tiempo agotado), no existe
tal identificador y `gpu_solicitud_id` queda en `null`; lo mismo ocurre con los fallos que el
backend detecta por sí mismo, como Storage o la base de datos. Un fallo posterior a la respuesta
correcta del servicio, como la descarga del resultado, conserva el identificador de esa
respuesta. Si la falla ocurre después de registrar el procesamiento (Storage, tiempo
agotado, servicio inaccesible, base de datos), el procesamiento también pasa a `fallo` con el
código de [api.md §3](api.md). La respuesta de error lleva el `procesamientoId`. Si ya se había
subido el resultado, se elimina de Storage; el original se conserva. La modificación a `fallo`
solo afecta a una fila que sigue en `aplicando` y que pertenece al usuario del token. Que no pueda
registrarse el fallo no cambia la respuesta a la aplicación, y la falla se anota en los registros.
Si la aplicación cierra la conexión antes de terminar, el procesamiento pasa a `fallo` con el
código `solicitud_cancelada`. Los pasos que modifican el historial (el registro de la fila, la
transacción de métricas y el cierre en `fallo`) no dependen de la suscripción de la aplicación: una
cancelación no los interrumpe a la mitad, de modo que nunca queda una fila en `aplicando` ni una
transacción abierta. La cancelación espera a que termine el registro de la fila y la cierra; si la
transacción de métricas ya estaba en curso, se completa y el procesamiento termina en `lista`. El
resultado ya subido solo se elimina cuando la fila se cerró como `fallo`. Ningún intento fallido se
presenta como exitoso y la falla de una
solicitud no afecta a las siguientes.

**Correspondencia.** El mismo `procesamiento_id` vincula la fila del historial, el original y
el resultado (el original de una foto con varios procesamientos lo comparten todos, por lo que lo
identifica la `original_clave`); `gpu_solicitud_id` vincula la fila, también cuando terminó en `fallo` por una respuesta de error del servicio, con el registro del servicio. Cada solicitud
usa sus propios búferes, de modo que los datos de dos usuarios no se mezclan aunque se procesen
al mismo tiempo.

### Procesar sobre un original ya subido

Los procesamientos de una misma foto comparten el archivo original: todas sus filas guardan la
misma `original_clave`, que actúa como clave del grupo y no requiere columnas ni tablas nuevas.
`POST /procesamientos` acepta, en lugar de la parte `imagen`, la parte `originalDe`
([api.md §6.2.1](api.md)) y sigue estos pasos:

1. **Validación previa.** Se comprueban que no lleguen a la vez `imagen` y `originalDe`, el
   filtro y sus parámetros, y que `originalDe` sea un UUID, sin acceder a la base ni a Storage.
2. **Reserva.** En una transacción R2DBC, el repositorio toma el bloqueo del grupo
   (`pg_advisory_xact_lock` sobre un hash de la `original_clave`), vuelve a leer el origen
   —propio, en `lista`— y busca las filas propias del grupo con el mismo filtro que estén en
   `lista` o en `aplicando` desde hace menos de 5 minutos. Los parámetros se comparan
   completados con los valores por defecto del catálogo y en forma canónica
   (`ValidadorFiltros.aplicados`), porque una fila terminada guarda los parámetros que aplicó la
   GPU y una en curso los pedidos. Si hay una en `lista` se devuelve (200); si hay una en
   `aplicando`, se responde 409 `procesamiento_en_curso`; si no hay ninguna, se inserta la fila en
   `aplicando` con la misma `original_clave` y se confirma la transacción. El bloqueo se libera al
   confirmarla, de modo que la segunda de dos solicitudes idénticas simultáneas ya ve la fila de la
   primera.
3. **Original.** Se descarga de Storage (`GET /storage/v1/object/originales/{ruta}`, con el
   límite de 25 MB en memoria) y se identifica su formato por los bytes. No se sube nada a
   `originales`.
4. **Resto del flujo.** Desde la llamada a la GPU, igual que con una imagen nueva: resultado
   propio `resultados/{usuario_id}/{procesamiento_id}.jpg`, URL firmadas y persistencia de
   métricas. Una falla, o la cancelación de la aplicación, deja la fila en `fallo` y no toca el
   original compartido.

**Eliminación.** `DELETE /procesamientos/{id}` toma el mismo bloqueo del grupo antes de borrar la
fila, y la sentencia que la borra devuelve también si otra fila conserva la misma `original_clave`.
Solo si ninguna la usa se elimina el archivo original de Storage. Con el bloqueo, eliminar el
origen mientras otra solicitud lo reutiliza tiene dos desenlaces posibles, ambos coherentes: la
fila nueva se registra primero y el original se conserva, o la fila de origen se elimina primero y
la solicitud responde 404. Nunca queda una fila que apunte a un original que ya no existe. Un
original huérfano por una falla de Storage tras la eliminación se registra como advertencia,
como en el resto de archivos.

### Historial por foto

El agrupamiento de `GET /historial/fotos` y de `GET /procesamientos/{id}/foto`
([api.md §6.3.1 y §6.3.2](api.md)) usa la misma `original_clave` y no requiere migraciones:

- **Lista de fotos.** Una sola consulta reduce las filas del usuario a una por foto (el
  procesamiento más reciente, con `distinct on (original_clave)`), aplica el cursor sobre la fecha
  y el id de esa fila, recorta a `limite + 1` fotos y une el resultado con todas las filas de esas
  fotos. Como el recorte se hace sobre las fotos y no sobre los procesamientos, ninguna foto se
  reparte entre dos páginas. El cursor es el mismo `(creado, id)` de las demás listas.
- **Ficha de una foto.** Una consulta lee todas las filas de la foto del procesamiento indicado
  unidas a sus métricas, y otra, los kernels de esas filas. Ambas incluyen al propietario en la
  condición, tanto la del procesamiento como la del grupo, de modo que una foto ajena es
  indistinguible de una inexistente (404).
- **URL firmadas.** Se reúnen los archivos de toda la página, se firman sin repetir ninguno y con
  ocho firmas simultáneas como máximo, y después se arman las respuestas. El original de una foto
  sin ningún procesamiento en `lista` puede no haberse subido: su URL queda en `null` en lugar de
  hacer fallar la página.
- **Publicación.** `publicacionId` sale de la publicación que referencia al procesamiento
  (`publicaciones.procesamiento_id`, único), con una subconsulta en cada lectura del historial.

## 5. Concurrencia y operaciones bloqueantes

- Toda operación devuelve `Mono` o `Flux`. No se usan `.block()`, `Thread.sleep`, JDBC ni
  `RestTemplate`. Una solicitud que espera al servicio de GPU no ocupa un hilo: los hilos de
  Reactor Netty siguen atendiendo otras peticiones mientras tanto.
- El servicio de GPU ejecuta las solicitudes de una en una, con una cola de hasta 4
  ([servicio-gpu/ejecucion.md §5](servicio-gpu/ejecucion.md)). El backend no agrega una cola propia: cuando el
  servicio responde 429 `cola_llena`, el backend registra el fallo y responde 429 a la
  aplicación, que ofrece reintentar. Así el rechazo controlado queda visible en el historial y
  en las pruebas de carga.
- Tiempos de espera de `WebClient` del servicio de GPU: 5 s para conectar, 120 s para
  `POST /api/procesar` (cubre la cola llena con la máscara de 21×21 en imágenes grandes) y 30 s
  para la descarga del resultado (`upsglam.gpu.tiempo-conexion`, `tiempo-procesar` y
  `tiempo-descarga`). El cliente de Storage usa 2 s para conectar y 15 s por operación
  (`upsglam.storage.tiempo-conexion` y `upsglam.storage.tiempo-respuesta`).
- Las conexiones con el servicio de GPU se reutilizan, pero una conexión sin uso durante más de
  3 s (`upsglam.gpu.tiempo-inactividad`) se descarta, antes de que el servicio la cierre por su
  propio tiempo de inactividad (5 s). Si aun así una conexión se cierra antes de recibir la
  respuesta, la descarga del resultado, que es una lectura, se repite una vez en otra conexión;
  el envío de la imagen no se repite.
- Los `WebClient` de cada integración son beans calificados (`clienteWebGpu` y
  `clienteWebStorage`) y se inyectan con `@Qualifier`.
- Las partes `multipart/form-data` de un archivo se leen como flujo de `PartEvent` y se reúnen en
  memoria con un límite de tamaño, sin archivos temporales. Si el archivo supera el límite, se
  consume el resto del cuerpo sin guardarlo y se responde 413: cancelar la lectura a la mitad
  provoca errores de conteo de referencias en Reactor Netty.
- El pool de R2DBC se limita a 5 conexiones, porque el pooler de sesión de Supabase reserva una
  conexión de PostgreSQL por cada una.
- Si una biblioteca solo ofrece una API bloqueante, se envuelve con
  `Mono.fromCallable(…).subscribeOn(Schedulers.boundedElastic())`. En el diseño actual no se
  prevé ningún caso.

### 5.1 Traducción de los errores del servicio de GPU

`integracion/ClienteGpu` traduce cada respuesta de error del servicio, por el código `error` de
su cuerpo y nunca por su texto, a un `ErrorGpu` con el estado HTTP y el `codigo` de
[api.md §3](api.md). El texto `detalle` del servicio no se envía a la aplicación: se conserva
en el error (`detalleServicio`) para registrarlo en el historial.

| Servicio de GPU (HTTP, `error`) | Backend (HTTP, `codigo`) |
|---|---|
| 413 `archivo_muy_grande`, `lado_excedido`, `pixeles_excedidos` | 413, el mismo código |
| 415 `formato_no_admitido`, `imagen_danada` | 415, el mismo código |
| 422 `imagen_muy_pequena`, `parametro_invalido` | 422, el mismo código |
| 429 `cola_llena` | 429 `cola_llena` |
| 503 `gpu_no_disponible`, 507 `memoria_gpu_insuficiente` | 503 `gpu_no_disponible` |
| 500 `error_cuda`, `error_interno` | 502 `error_procesamiento` |
| 404 `resultado_no_encontrado` (el resultado ya no existe al descargarlo) | 502 `error_procesamiento` |
| Conexión rechazada o cortada, o servicio inaccesible | 503 `gpu_no_disponible` |
| Tiempo máximo superado | 504 `tiempo_agotado` |
| Respuesta 200 incompleta o ilegible | 502 `error_procesamiento` |

Si la respuesta de error trae un código que el backend no conoce, o un cuerpo que no puede
leerse, decide el estado HTTP: 429 se traduce como `cola_llena`, 503 y 507 como
`gpu_no_disponible` y cualquier otro estado como `error_procesamiento`. El cliente no reintenta
ninguna solicitud.

## 6. Tiempo real

Los cambios de me gusta y comentarios, y las publicaciones públicas nuevas, se difunden con
Server-Sent Events ([api.md §10](api.md)). Cada operación que modifica un me gusta o un comentario
o crea una publicación pública, después de confirmarse en la base, emite un evento en un `Sinks.Many` multidifusión. Cada conexión de
`GET /eventos` se suscribe a ese flujo y filtra los eventos según la visibilidad de la
publicación para su usuario. Supabase Realtime no se utiliza.

**Componentes.**

| Clase | Responsabilidad |
|---|---|
| `social/EmisorEventosSociales` | Punto único de emisión: `SocialService` lo invoca una vez por cada cambio de me gusta o de comentarios, y `PublicacionesService` una vez por cada publicación pública creada (`EventoSocial.PublicacionCreada`), después de confirmarlo en la base, con un `EventoSocial` que incluye el autor de la publicación y si es privada. Un fallo del emisor se registra y no altera la respuesta de la operación |
| `social/EmisorEventosSocialesNulo` | Emisor por defecto, marcado como `@Fallback`: descarta los eventos. Lo reemplaza `EmisorEventosSse` sin duplicar beans |
| `eventos/EmisorEventosSse` | Difusión en memoria con un `Sinks.Many` multidifusión sin memoria. Entrega a cada conexión solo los eventos de las publicaciones que puede ver, retiene un número y un tiempo acotados de eventos para un cliente lento y completa todas las conexiones en cuanto el contexto empieza a cerrarse |
| `eventos/EventosService` | Arma el flujo de una conexión: nombres y datos de cada evento, comentario inicial y comentario de mantenimiento cada 25 s |
| `eventos/EventosController` | Ruta `GET /eventos` con `text/event-stream`; el usuario sale del claim `sub` |

**Visibilidad.** Un evento de una publicación pública llega a todos los usuarios con sesión y el de
una privada, solo a su autor. El evento lleva la visibilidad que la publicación tenía al emitirse y
el filtro no consulta la base de datos. La publicación nueva sigue una regla propia: se entrega a
todos los usuarios conectados menos a su autor, que ya la recibe en la respuesta de la creación, y
nunca se emite si es privada. El flujo no conserva eventos: quien se conecta después no
recibe los anteriores, de modo que un cambio posterior de privacidad no expone nada ya emitido. Como
la entrega es inmediata, la ventana en la que una publicación que acaba de volverse privada aún
podría recibir un evento emitido justo antes es de milisegundos; para un cliente lento, esa
ventana se limita descartando los eventos retenidos más de `upsglam.eventos.edad-maxima` (5 s) y
conservando como máximo `upsglam.eventos.capacidad` (256) por conexión.

**Ciclo de vida.** Cada conexión queda suscrita antes de recibir el comentario inicial y se retira del flujo
al cancelarse, tanto si el cliente cierra la conexión de forma ordenada como si se corta. Las
emisiones simultáneas de varios hilos se serializan sin bloquear. Emitir sin conexiones abiertas no
tiene efecto. Al cerrarse el contexto de Spring (por ejemplo, con la señal `SIGTERM` de `docker compose stop`),
`EmisorEventosSse` completa el flujo al recibir `ContextClosedEvent`, que se publica antes de detener
ningún componente. Debe ser en ese momento: el apagado ordenado del servidor espera a que terminen las
solicitudes activas y las conexiones de eventos no terminan por sí solas, de modo que cerrarlas
después (por ejemplo, en un método `@PreDestroy`) las dejaría abiertas hasta agotar el plazo.

## 7. Registros

- Cada procesamiento se registra en una línea con `procesamientoId`, `gpuSolicitudId`,
  usuario, filtro, estado y `ms_total_api`, para correlacionarlo con los registros del servicio
  de GPU.
- Los registros nunca contienen tokens, claves, contraseñas ni URL firmadas.

## 8. Contenedores

El backend se construye con un `Dockerfile` multietapa en `upsglam_backend/` y se ejecuta junto
con el servicio de GPU mediante `infra/docker-compose.yml` ([configuracion.md](configuracion.md)).
Dentro de la red de Compose, el backend llega al servicio de GPU por su nombre (`gpu`) y nunca
por `localhost`.
