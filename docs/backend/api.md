# API REST del backend

**Estado:** implementado. Están disponibles `GET /salud`, el formato de errores de
la sección 3, la paginación por cursor de la sección 2 (la usan `GET /historial`,
`GET /publicaciones` y `GET /usuarios/{id}/publicaciones`), las rutas de perfiles
`GET /usuarios/disponible`, `GET /yo`, `PATCH /yo`, `PUT /yo/avatar` y `GET /usuarios/{id}` de la
sección 5, todas las rutas de procesamientos e historial de la sección 6 (`GET /filtros`,
`POST /procesamientos`, `GET /historial`, `GET /procesamientos/{id}`,
`GET /procesamientos/{id}/metricas` y `DELETE /procesamientos/{id}`) y todas las rutas de
publicaciones de la sección 7 (`POST /publicaciones`, `GET /publicaciones`,
`GET /usuarios/{id}/publicaciones`, `GET`, `PATCH` y `DELETE /publicaciones/{id}`) y todas las de
me gusta y comentarios de la sección 8 (`PUT` y `DELETE /publicaciones/{id}/me-gusta`, `GET` y `POST
/publicaciones/{id}/comentarios` y `DELETE /comentarios/{id}`) y todas las de seguidores de la
sección 9 (`PUT` y `DELETE /usuarios/{id}/seguir`, `GET /usuarios/{id}/seguidores` y
`GET /yo/seguidos`) y el flujo de eventos en tiempo real de la sección 10 (`GET /eventos`). Este documento define el contrato que el backend debe cumplir y que la aplicación móvil consume.

## 1. Convenciones generales

- **Base:** `{API_URL}` = `http://<servidor>:8080/api`. La aplicación la recibe al compilar
  mediante `--dart-define` ([regla 07](../frontend/reglas/07-sesion-y-token.md)). Todas las
  rutas de este documento son relativas a esa base.
- **Autenticación:** toda ruta exige la cabecera `Authorization: Bearer <token>` con el token
  de acceso emitido por Supabase Auth, salvo las marcadas como **pública**
  ([seguridad.md](seguridad.md)).
- **Formato:** JSON en UTF-8, con nombres de campo en `camelCase` iguales a los esquemas de la
  [regla 08](../frontend/reglas/08-datos-y-cache.md). Las fechas se expresan en ISO 8601 UTC
  (`2026-11-25T15:04:05Z`) y los identificadores como texto.
- **Imágenes:** la API nunca devuelve el contenido de una imagen. Devuelve una URL firmada de
  Supabase Storage con vigencia de una hora (`imagenUrl`, `originalUrl`, `resultadoUrl`) y la
  ruta estable del archivo (`imagenClave`, `originalClave`, `resultadoClave`), que la
  aplicación usa como clave de caché. Los avatares se entregan con su URL pública.
- **Registro, inicio y cierre de sesión:** la aplicación los realiza directamente con Supabase
  Auth. El backend no expone rutas de autenticación.
- **Métricas de GPU:** son privadas del propietario del procesamiento. No forman parte de los
  procesamientos que devuelven el historial, el detalle ni la creación; se entregan en la ficha
  técnica de la foto (sección 6.3.2) y en la ruta de métricas de un procesamiento (sección 6.4).

## 2. Paginación por cursor

Las listas reciben `limite` y `cursor` como parámetros de consulta. La primera página se pide
sin cursor.

```
GET /publicaciones?limite=10&cursor=<cursor>
```

```json
{
  "elementos": [],
  "siguienteCursor": "MjAyNi0xMS0yNVQxNTowNDowNVp8M2Y...",
  "hayMas": true
}
```

- El orden es por fecha y después por id, descendente, salvo en los comentarios, que se
  ordenan de forma ascendente.
- El cursor codifica en Base64 URL la fecha y el id del último elemento entregado. Es opaco:
  la aplicación lo devuelve sin interpretarlo.
- `siguienteCursor` es `null` y `hayMas` es `false` cuando no quedan elementos.
- `limite` admite enteros de 1 a 50. Si se omite, se usa el de la tabla siguiente. Un límite
  fuera de rango o un cursor que no puede decodificarse producen 422 `campo_invalido`.

| Lista | Ruta | Límite por defecto | Orden |
|---|---|---|---|
| Inicio | `GET /publicaciones` | 10 | Descendente |
| Publicaciones de un usuario | `GET /usuarios/{id}/publicaciones` | 18 | Descendente |
| Comentarios | `GET /publicaciones/{id}/comentarios` | 20 | Ascendente |
| Historial | `GET /historial` | 15 | Descendente |
| Historial por foto | `GET /historial/fotos` | 10 | Descendente por el procesamiento más reciente de cada foto |
| Seguidores | `GET /usuarios/{id}/seguidores` | 20 | Descendente |
| Seguidos | `GET /yo/seguidos` | 20 | Descendente |

## 3. Errores

Toda respuesta de error usa el formato `application/problem+json` (RFC 9457) con un campo
adicional `codigo`, estable y en `snake_case`. La aplicación decide la alerta por el código HTTP
y por `codigo`, nunca por el texto de `detail`
([regla 05](../frontend/reglas/05-alertas.md)).

```json
{
  "type": "about:blank",
  "title": "Unprocessable Content",
  "status": 422,
  "detail": "La descripción admite hasta 150 caracteres",
  "instance": "/api/yo",
  "codigo": "campo_invalido",
  "campo": "descripcion"
}
```

- `campo` solo aparece cuando el error corresponde a un dato concreto de la petición; la
  aplicación muestra el error bajo ese campo.
- `procesamientoId` aparece en los errores de `POST /procesamientos` cuando la solicitud llegó
  a registrarse en el historial.
- Las respuestas de error no contienen trazas de pila ni mensajes internos de la base de datos.

| HTTP | `codigo` | Causa |
|---|---|---|
| 400 | `cuerpo_invalido` | JSON mal formado, campo con tipo equivocado (por ejemplo, un número donde se espera texto) o parte multipart ausente |
| 401 | `no_autenticado` | Token ausente, caducado, con firma inválida o con emisor o audiencia distintos |
| 403 | `prohibido` | El recurso existe y es visible, pero la operación corresponde a otro usuario |
| 404 | `no_encontrado` | El recurso no existe o no es visible para el usuario |
| 409 | `ya_publicado` | El procesamiento ya tiene una publicación |
| 409 | `procesamiento_no_listo` | Se intenta publicar un procesamiento en `aplicando` o `fallo` |
| 409 | `procesamiento_en_curso` | Se intenta eliminar un procesamiento que sigue en `aplicando`, o se pide el mismo filtro con los mismos parámetros sobre un original que ya se está procesando |
| 413 | `archivo_muy_grande` | La imagen supera 25 MB (o 2 MB en el avatar) |
| 413 | `lado_excedido`, `pixeles_excedidos` | Límites del servicio de GPU |
| 415 | `formato_no_admitido` | El contenido no es JPG, PNG ni WEBP; se determina por los bytes iniciales y no por la extensión |
| 415 | `imagen_danada` | El servicio de GPU no puede leer los píxeles |
| 422 | `campo_invalido` | Un dato no cumple su regla (longitud, rango, cursor, límite) |
| 422 | `parametro_invalido` | Filtro desconocido o parámetro fuera de rango; `campo` indica cuál |
| 422 | `imagen_muy_pequena` | Un lado mide menos de 64 px |
| 429 | `cola_llena` | El servicio de GPU alcanzó su capacidad; puede reintentarse tras unos segundos |
| 502 | `error_procesamiento` | El servicio de GPU respondió `error_cuda`, `error_interno` o `resultado_no_encontrado`, o entregó una respuesta incompleta |
| 502 | `storage_no_disponible` | Supabase Storage rechazó o no respondió la operación |
| 503 | `gpu_no_disponible` | El servicio de GPU no responde, no tiene GPU o no tiene memoria suficiente |
| 504 | `tiempo_agotado` | El servicio de GPU no respondió dentro del tiempo máximo |
| 500 | `error_interno` | Falla inesperada |
| 404 | `no_encontrado` | También se usa cuando la ruta no existe |
| 405 | `metodo_no_permitido` | El método HTTP no está permitido en la ruta |
| 406 | `no_aceptable` | La ruta no puede responder en el formato pedido |
| 4xx | `solicitud_invalida` | Otra petición incorrecta que no corresponde a ningún código anterior |

**Decisión.** Para un recurso privado ajeno (publicación privada, procesamiento) se responde
404 y no 403, de modo que no se revela su existencia. Se responde 403 cuando el recurso es
visible pero la operación no corresponde al usuario, por ejemplo, editar una publicación
pública ajena.

## 4. Salud

### `GET /salud` · pública

```json
{ "estado": "ok", "baseDeDatos": "ok", "gpu": "ok" }
```

- `baseDeDatos` y `gpu` valen `ok` o `no_disponible`. `estado` vale `ok` solo si la base de
  datos responde; la falta de GPU no impide las funciones sociales y se informa en `gpu`.
- `gpu` vale `ok` cuando `GET /api/salud` del servicio de GPU responde con un estado 2xx. Un
  estado de error (503 sin GPU), un servicio inaccesible o una respuesta que tarda más de 3 s
  la informan como `no_disponible`; la consulta de salud nunca falla por ello.
- Responde 200 cuando `estado` es `ok` y 503 en caso contrario. La usa la comprobación de salud
  de Docker Compose.

## 5. Perfiles

### `GET /usuarios/disponible?usuario={usuario}` · pública

Comprueba, antes del registro, si un nombre de usuario puede usarse. Es pública porque la
persona todavía no tiene sesión.

```json
{ "usuario": "paul_s", "disponible": true }
```

- La comparación no distingue mayúsculas.
- Un usuario que no cumple `^[A-Za-z0-9._]{3,20}$` responde 422 `campo_invalido` con
  `campo: "usuario"`.

### `GET /yo`

Perfil propio, con `correo` obtenido de `auth.users`.

```json
{
  "id": "", "usuario": "", "nombre": "", "correo": "", "descripcion": "", "avatarUrl": null,
  "publicaciones": 0, "meGusta": 0, "seguidores": 0, "loSigo": false
}
```

- `publicaciones` cuenta todas las publicaciones propias, incluidas las privadas.
- `meGusta` es el total de me gusta recibidos en las publicaciones propias, incluidas las
  privadas.
- `loSigo` es siempre `false` en el perfil propio.
- `avatarUrl` es `null` mientras la persona no haya subido un avatar.
- 404 `no_encontrado` si la cuenta no tiene perfil.

### `PATCH /yo`

```json
{ "nombre": "Paul Sebastián", "descripcion": "Fotografía y filtros" }
```

- Ambos campos son opcionales; al menos uno debe enviarse.
- `nombre`: de 3 a 60 caracteres sin contar los espacios exteriores, que se eliminan.
  `descripcion`: hasta 150 caracteres, también sin los espacios exteriores; una descripción
  vacía borra la anterior. La longitud se cuenta en caracteres Unicode, igual que en la base de
  datos.
- `usuario` y `correo` no se modifican; si se envían, la respuesta es 422 `campo_invalido` con
  ese campo. Un cuerpo sin `nombre` ni `descripcion` también responde 422 `campo_invalido`, sin
  `campo`.
- Respuesta 200 con el perfil propio actualizado.

### `PUT /yo/avatar`

Petición `multipart/form-data` con la parte `imagen` (JPG, PNG o WEBP, hasta 2 MB).

- El formato se determina por los bytes iniciales del archivo, no por su extensión ni por el
  tipo que declara la aplicación. Un archivo que no es JPG, PNG ni WEBP, o que está vacío,
  responde 415 `formato_no_admitido`; uno de más de 2 MB responde 413 `archivo_muy_grande`.
  Ambas comprobaciones se hacen antes de acceder a Storage.
- Sin la parte `imagen`, o con `imagen` como campo de texto en lugar de archivo, responde 400
  `cuerpo_invalido`. Una petición que no es `multipart/form-data` responde 415
  `formato_no_admitido`.
- El archivo se guarda en `avatares/{usuario_id}/{id_nuevo}.{ext}`, con `{id_nuevo}` generado
  por el backend y `{ext}` según el formato detectado. Se actualiza `perfiles.avatar_url` con su
  URL pública y después se elimina el avatar anterior.
- Si no puede guardarse la URL en el perfil, se elimina el archivo recién subido. Si falla la
  eliminación del avatar anterior, el cambio se mantiene, la falla se registra y el archivo
  anterior queda en el bucket. Solo se elimina un archivo de la carpeta del propio usuario.
- Si Storage rechaza o no responde la operación, responde 502 `storage_no_disponible` y el
  perfil no cambia.
- Respuesta 200 con el perfil propio actualizado. `avatarUrl` es pública y se puede descargar
  sin sesión. La red de distribución de Supabase puede seguir sirviendo unos instantes la copia
  en caché de la URL del avatar anterior, aunque el archivo ya no exista en el bucket.

### `GET /usuarios/{id}`

Perfil de cualquier usuario, sin `correo`.

- `publicaciones` cuenta solo las públicas, salvo que el perfil sea el propio. `meGusta` cuenta
  los recibidos en esas mismas publicaciones.
- `loSigo` indica si el usuario del token sigue a este perfil.
- Un `id` que no es un UUID se trata como inexistente.
- 404 `no_encontrado` si no existe.

## 6. Procesamientos e historial

### 6.1 `GET /filtros`

Catálogo de filtros y parámetros admitidos, igual al de
[servicio-gpu/filtros.md §1](servicio-gpu/filtros.md). El backend lo mantiene como configuración propia
(`upsglam.filtros` en `application.yaml`) para validar las solicitudes sin consultar al servicio
de GPU. Cualquier usuario autenticado recibe el mismo catálogo; el resto de métodos responde
405 `metodo_no_permitido`.

```json
[
  { "filtro": "media", "parametros": [
      { "nombre": "nivel", "tipo": "opcion", "valores": ["bajo", "medio", "fuerte"], "defecto": "medio" } ] },
  { "filtro": "nitidez", "parametros": [
      { "nombre": "intensidad", "tipo": "numero", "minimo": 0, "maximo": 2, "defecto": 1 } ] },
  { "filtro": "laplaciano", "parametros": [
      { "nombre": "intensidad", "tipo": "numero", "minimo": 3, "maximo": 10, "defecto": 6 } ] },
  { "filtro": "relieve", "parametros": [
      { "nombre": "intensidad", "tipo": "numero", "minimo": 0, "maximo": 2, "defecto": 1 } ] },
  { "filtro": "ups", "parametros": [] },
  { "filtro": "cromatica", "parametros": [
      { "nombre": "variante", "tipo": "opcion", "valores": ["horizontal", "vertical", "extremo"], "defecto": "horizontal" } ] }
]
```

- Un parámetro de tipo `opcion` incluye `valores`; uno de tipo `numero` incluye `minimo` y
  `maximo`, ambos admitidos. Los campos que no corresponden al tipo no aparecen.
- La validación de una solicitud (filtro desconocido, opción inexistente, número fuera de
  rango o que no es un número) responde 422 `parametro_invalido` con el `campo` del
  parámetro, o `filtro` si el filtro no existe. Los parámetros que el filtro no usa se ignoran
  sin examinarse. Los números se aceptan con decimales y se envían al servicio normalizados
  (`1.50` se envía como `1.5`).

### 6.2 `POST /procesamientos`

Aplica un filtro a una imagen. La respuesta se entrega cuando el procesamiento termina, con
éxito o con error.

Petición `multipart/form-data`:

| Parte | Obligatoria | Valores |
|---|---|---|
| `imagen` | Una de las dos | JPG, PNG o WEBP, hasta 25 MB |
| `originalDe` | Una de las dos | Identificador de un procesamiento propio en `lista`, cuyo original se reutiliza (sección 6.2.1) |
| `filtro` | Sí | `media`, `nitidez`, `laplaciano`, `relieve`, `ups`, `cromatica` |
| `nivel`, `intensidad`, `variante` | No | Según el filtro (sección 6.1) |

Cada solicitud lleva `imagen` u `originalDe`, nunca las dos. Una foto nueva se envía con
`imagen`; para aplicar otro filtro a una foto que ya se subió, se envía `originalDe` y no se
vuelve a transferir la imagen.

Validación previa, sin registrar la solicitud en el historial ni acceder a Storage:

- Ni `imagen` ni `originalDe`, o las dos a la vez, o `originalDe` vacío: 400 `cuerpo_invalido`.
  Parte `imagen` enviada como campo de texto en lugar de archivo: 400 `cuerpo_invalido`. Una
  petición que no es `multipart/form-data`: 415 `formato_no_admitido`.
- Más de 25 MB: 413 `archivo_muy_grande`.
- Bytes iniciales que no corresponden a JPG, PNG ni WEBP, o archivo vacío: 415
  `formato_no_admitido`. El formato se determina por los bytes y no por la extensión ni por el tipo
  que declara la aplicación.
- Parte `filtro` ausente: 400 `cuerpo_invalido`. Filtro desconocido o parámetro fuera de rango:
  422 `parametro_invalido` con `campo`. Un parámetro que el filtro no utiliza se ignora, igual
  que en el servicio de GPU.

Las partes pueden llegar en cualquier orden. Las comprobaciones se hacen en el orden de la lista.
Con `originalDe`, el filtro y sus parámetros se validan antes de buscar el procesamiento de origen
(sección 6.2.1).

Superada la validación, la solicitud se registra en el historial y se procesa según el flujo de
[arquitectura.md §4](arquitectura.md). Respuesta 201 con el procesamiento en estado `lista` (200 con
el ya existente, en el caso de la sección 6.2.1):

```json
{
  "id": "", "filtro": "media", "parametros": { "nivel": "medio" },
  "estado": "lista",
  "originalUrl": "", "originalClave": "originales/{usuario_id}/{id}.webp",
  "resultadoUrl": "", "resultadoClave": "resultados/{usuario_id}/{id}.jpg",
  "creado": "2026-11-25T15:04:05Z", "publicacionId": null
}
```

- `parametros` contiene los valores aplicados por el servicio, incluidos los valores por
  defecto. Un filtro sin parámetros, como `ups`, devuelve un objeto vacío.
- `originalClave` conserva la extensión del formato detectado (`jpg`, `png` o `webp`);
  `resultadoClave` siempre termina en `jpg`. Los procesamientos de una misma foto comparten el
  archivo original y, por tanto, la misma `originalClave`: la aplicación la usa para agruparlos
  (sección 6.2.1).
- `creado` se expresa en UTC con precisión de segundos.
- `publicacionId` es el identificador de la publicación creada a partir del procesamiento, o
  `null` mientras no esté publicado. Un procesamiento recién creado siempre lo trae en `null`; uno
  existente que devuelve la respuesta 200 de la sección 6.2.1 puede traer el de su publicación.
  La clave siempre está presente.
- Si el servicio de GPU responde con error, el procesamiento queda en `fallo` y la respuesta es
  el error correspondiente de la sección 3, con `procesamientoId`. El intento queda visible en
  el historial y nunca se presenta como exitoso. Lo mismo ocurre ante una falla de Storage, un
  tiempo agotado o un error interno posterior al registro. La fila guarda en `error_codigo` el
  código del servicio de GPU cuando existe (`cola_llena`, `imagen_muy_pequena`, `error_cuda`…) y,
  si no, el código de la sección 3 (`gpu_no_disponible`, `tiempo_agotado`,
  `storage_no_disponible`, `error_interno`), y en `error_detalle`, el detalle del servicio o el
  texto del error, con un máximo de 500 caracteres.
- Un fallo no registra métricas ni resultado. El original ya subido se conserva, porque forma
  parte del intento visible en el historial; el resultado que se hubiera subido antes de la
  falla se elimina.
- Si la aplicación cierra la conexión antes de que termine la solicitud, el procesamiento queda en
  `fallo` con `error_codigo` igual a `solicitud_cancelada`, sea cual sea el momento de la
  cancelación, incluso mientras se inserta la fila. Si en ese momento ya se estaba guardando el
  resultado en la base de datos, esa transacción no se interrumpe y el procesamiento termina en
  `lista`. En ningún caso permanece en `aplicando`.
- Con el servicio de GPU detenido, la respuesta tarda lo que el cliente espera para conectar
  (5 s) más la subida del original a Storage; después responde 503 `gpu_no_disponible`.

#### 6.2.1 Procesar sobre el original de otro procesamiento

Con `originalDe` en lugar de `imagen`, el backend toma el original del procesamiento indicado,
lo descarga de Storage y lo envía al servicio de GPU. No se vuelve a subir ningún original: la
fila nueva guarda la misma `original_clave` que el procesamiento de origen y solo tiene
resultado propio. Todas las filas con la misma `originalClave` forman el grupo de una foto.

`originalDe` puede ser el identificador de cualquier procesamiento del grupo que esté en `lista`.
Los casos, en el orden en que se evalúan:

| Situación | Respuesta |
|---|---|
| `originalDe` no es un UUID, no existe, pertenece a otro usuario, o no está en `lista` (en `aplicando` o `fallo` no se garantiza que el original esté disponible) | 404 `no_encontrado`, sin registrar nada |
| Ya existe un procesamiento propio en `lista` con el mismo original, el mismo filtro y los mismos parámetros aplicados | **200** con ese procesamiento, con el esquema de la sección 6.2. No se llama al servicio de GPU, no se crea ninguna fila ni ningún archivo |
| Hay otra solicitud idéntica (mismo original, filtro y parámetros) todavía en `aplicando` | 409 `procesamiento_en_curso`, con el `procesamientoId` de la que sigue en curso, que puede consultarse con `GET /procesamientos/{id}` |
| Cualquier otro caso | **201** con el procesamiento nuevo, tras el flujo de [arquitectura.md §4](arquitectura.md) sin la subida del original |

- **Mismos parámetros.** Se comparan los parámetros que el filtro utiliza, con los valores por
  defecto de [la sección 6.1](#61-get-filtros) para los que se omiten. Omitir `nivel` equivale a
  pedir `medio`; `1.5` y `1.50` son el mismo número; un parámetro que el filtro no utiliza no
  cuenta. Un procesamiento en `fallo` nunca se devuelve: se vuelve a procesar.
- **Una sola fila por filtro y parámetros.** La decisión entre devolver, rechazar o crear se toma
  en una transacción con el grupo de la foto bloqueado, de modo que dos solicitudes idénticas y
  simultáneas no crean dos filas: una crea el procesamiento (201) y las demás reciben 200, si ya
  terminó, o 409 `procesamiento_en_curso`, si sigue en curso. La aplicación puede reintentar
  la solicitud tras unos segundos o consultar el procesamiento indicado. Una fila en `aplicando`
  con más de 5 minutos se considera abandonada y no cuenta como solicitud en curso.
- **Fallos.** Si tras registrarse la fila falla la descarga del original (502
  `storage_no_disponible`), el servicio de GPU o cualquier paso posterior, el procesamiento queda
  en `fallo`, con las mismas reglas que una imagen nueva. El original compartido no se elimina.
- **Eliminación.** El original se conserva mientras alguna fila del grupo lo use
  (sección 6.5), de modo que `originalDe` no puede apuntar a un archivo que se elimine
  durante la solicitud: o la fila nueva se registra antes y el original se conserva, o el
  original ya se eliminó y la solicitud responde 404.
- **Validación previa.** Antes de buscar el origen se comprueban el filtro y los parámetros
  (400 o 422, sección 6.2). Con `originalDe` no se acepta `imagen`, así que 413 y 415 no
  aparecen por la imagen.

### 6.3 `GET /historial` y `GET /procesamientos/{id}`

`GET /historial` devuelve, paginados por cursor (sección 2, 15 elementos por defecto), los
procesamientos del usuario del token con el esquema de la sección 6.2, del más nuevo al más
antiguo. Incluye los procesamientos en cualquier estado, también los fallidos. Un historial vacío
devuelve `elementos` vacío, `siguienteCursor` nulo y `hayMas` falso. `GET /procesamientos/{id}`
devuelve uno solo.

- `resultadoUrl` y `resultadoClave` son `null` salvo en estado `lista`. En ese estado las dos
  URL son firmadas y vigentes una hora, y se firman de nuevo en cada consulta.
- Un procesamiento en `fallo` incluye además `error`, con el código del servicio
  (`cola_llena`, `imagen_danada`…) o, si el servicio no llegó a responder, el código propio de la
  sección 3 (`gpu_no_disponible`, `storage_no_disponible`…). En los demás estados el campo no
  aparece. Este campo no forma parte de la regla 08 y la aplicación puede ignorarlo.
- Los procesamientos de una misma foto tienen la misma `originalClave` (y la misma imagen en
  `originalUrl`). La ruta de la sección 6.3.1 los entrega ya agrupados.
- `publicacionId` es el identificador de la publicación creada a partir del procesamiento, o
  `null` si no está publicado. La aplicación lo usa para ofrecer Publicar o Ver publicación. Un
  procesamiento cuya publicación se elimina vuelve a tener `publicacionId` nulo.
- `originalUrl` es `null` en un procesamiento que no está en `lista` cuando su original no
  llegó a subirse a Storage (por ejemplo, tras `storage_no_disponible`). La consulta no falla
  por ello.
- 404 `no_encontrado` si el procesamiento no existe, pertenece a otro usuario o el identificador
  no es un UUID.

#### 6.3.1 `GET /historial/fotos`

Historial agrupado por foto: cada elemento es una foto, identificada por su `originalClave`, con
todos los procesamientos que se le aplicaron. Pagina por cursor (sección 2, 10 fotos por defecto).

```json
{
  "elementos": [
    {
      "originalClave": "originales/{usuario_id}/{id}.png",
      "originalUrl": "",
      "creado": "2026-11-25T15:04:05Z",
      "procesamientos": [
        {
          "id": "", "filtro": "ups", "parametros": {}, "estado": "lista",
          "resultadoUrl": "", "resultadoClave": "resultados/{usuario_id}/{id}.jpg",
          "publicacionId": null, "creado": "2026-11-25T15:04:05Z"
        }
      ]
    }
  ],
  "siguienteCursor": null,
  "hayMas": false
}
```

- Las fotos van de la más reciente a la más antigua según su procesamiento más reciente, que
  puede ser uno aplicado después de otras fotos: una foto con un filtro nuevo sube al principio.
  El cursor codifica la fecha y el id de ese procesamiento.
- Una foto nunca se reparte entre dos páginas ni se repite: la página se recorta por fotos, y cada
  una llega con todos sus procesamientos, en cualquier estado. Si se aplica un filtro a una foto
  mientras se recorre la lista, esa foto pasa al principio y no vuelve a aparecer en las páginas
  siguientes.
- `procesamientos` nunca está vacía y va del procesamiento más nuevo al más antiguo. Cada
  elemento tiene el esquema de la sección 6.2 sin `originalUrl` ni `originalClave`, que son los
  de la foto. `resultadoUrl` y `resultadoClave` son `null` salvo en estado `lista`; un
  procesamiento en `fallo` incluye `error`; `publicacionId` es `null` si no está publicado.
- `originalUrl` es firmada y vigente una hora. Es `null` solo en una foto sin ningún procesamiento
  en `lista` cuyo original no llegó a subirse a Storage.
- `creado` de la foto es el del procesamiento más reciente, con precisión de segundos.
- La lista no incluye las métricas de GPU: esas se piden por foto (sección 6.3.2).
- 422 `campo_invalido` con `limite` o `cursor` inválidos. Un historial vacío devuelve `elementos`
  vacío, `siguienteCursor` nulo y `hayMas` falso.

#### 6.3.2 `GET /procesamientos/{id}/foto`

La foto de un procesamiento propio con todos sus procesamientos y la ficha técnica de GPU de
cada uno, de modo que la aplicación no necesita una consulta por filtro. `id` puede ser el de
cualquier procesamiento de la foto, en cualquier estado.

```json
{
  "originalClave": "originales/{usuario_id}/{id}.png",
  "originalUrl": "",
  "creado": "2026-11-25T15:04:05Z",
  "procesamientos": [
    {
      "id": "", "filtro": "ups", "parametros": {}, "estado": "lista",
      "resultadoUrl": "", "resultadoClave": "resultados/{usuario_id}/{id}.jpg",
      "publicacionId": null, "creado": "2026-11-25T15:04:05Z",
      "metricas": {
        "gpuSolicitudId": "0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f",
        "ancho": 1920, "alto": 1280, "hilosLanzados": 4915200,
        "msKernel": 4.46, "msCpuGpu": 3.3, "msGpuCpu": 3.2,
        "msTotalServicio": 94.8, "msTotalApi": 410.2,
        "tiemposServicio": { "decodificacion": 46.3, "cola": 0.1, "gpu": 37.2, "codificacion": 11.0, "total": 94.8 },
        "kernels": [
          { "orden": 1, "kernel": "sobel", "bloque": [16, 16], "grid": [120, 80], "hilos": 2457600, "ms": 1.1 },
          { "orden": 2, "kernel": "colorear_ups", "bloque": [16, 16], "grid": [120, 80], "hilos": 2457600, "ms": 3.36 }
        ]
      }
    }
  ]
}
```

- Los procesamientos tienen el orden y los campos de la sección 6.3.1, más `metricas`. La ficha
  de cada uno es la de la sección 6.4 sin `procesamientoId`, `filtro` ni `estado`, que ya trae el
  procesamiento: `gpuSolicitudId`, `ancho`, `alto`, `hilosLanzados`, `msKernel`, `msCpuGpu`
  (Host a Device), `msGpuCpu` (Device a Host), `msTotalServicio`, `msTotalApi`, `tiemposServicio`
  y `kernels`. Los píxeles de la imagen son `ancho` por `alto`.
- `metricas` está siempre presente. Si el procesamiento falló antes de lanzar kernels (o sigue
  en `aplicando`), los campos numéricos y `tiemposServicio` son `null` y `kernels` es una lista
  vacía, sin valores inventados. `gpuSolicitudId` puede existir aun así, si el servicio de GPU
  respondió con un error (sección 6.4).
- Los kernels van en el orden en que se lanzaron; `bloque` y `grid` tienen dos valores y `hilos` es
  el producto de los cuatro. `hilosLanzados` es la suma de los `hilos` de sus kernels.
- 404 `no_encontrado` si el procesamiento no existe, pertenece a otro usuario o el identificador
  no es un UUID. Las métricas son privadas del propietario.

### 6.4 `GET /procesamientos/{id}/metricas`

Métricas de GPU de un procesamiento propio, con la misma información que la ficha técnica de la
sección 6.3.2. Sirve para consultar un solo procesamiento, para la validación funcional y para
correlacionar las pruebas de carga con los registros del servicio.

```json
{
  "procesamientoId": "", "gpuSolicitudId": "0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f",
  "filtro": "laplaciano", "estado": "lista", "ancho": 1920, "alto": 1280,
  "hilosLanzados": 4915200, "msKernel": 4.46, "msCpuGpu": 3.3, "msGpuCpu": 3.2,
  "msTotalServicio": 94.8, "msTotalApi": 410.2,
  "tiemposServicio": { "decodificacion": 46.3, "cola": 0.1, "gpu": 37.2, "codificacion": 11.0, "total": 94.8 },
  "kernels": [
    { "orden": 1, "kernel": "convolucion_gris", "bloque": [16, 16], "grid": [120, 80], "hilos": 2457600, "ms": 1.1 },
    { "orden": 2, "kernel": "convolucion_gris", "bloque": [16, 16], "grid": [120, 80], "hilos": 2457600, "ms": 3.36 }
  ]
}
```

- Los kernels se listan en el orden en que se lanzaron. `bloque` y `grid` tienen dos valores
  (los kernels son de dos dimensiones) y `hilos` es el producto de los cuatro.
- Si el procesamiento falló antes de lanzar kernels, las métricas no existen: los campos
  numéricos y `tiemposServicio` son `null` y `kernels` es una lista vacía, sin valores
  inventados. `ancho` y `alto` también son `null` si no llegaron a conocerse.
- `gpuSolicitudId` es el identificador con el que el servicio de GPU registró la solicitud. Un
  procesamiento en `fallo` por una respuesta de error del servicio (por ejemplo 422
  `imagen_muy_pequena`) lo conserva, para cruzarlo con los registros del servicio. Es `null`
  cuando el servicio no llegó a responder (conexión rechazada, tiempo agotado) y en los fallos
  que ocurrieron antes de llamarlo.
- 404 `no_encontrado` si el procesamiento no existe, pertenece a otro usuario o el identificador
  no es un UUID.

### 6.5 `DELETE /procesamientos/{id}`

Elimina un procesamiento propio y sus archivos. Respuesta 204, sin cuerpo.

- Se eliminan la fila, con sus métricas y kernels, y los archivos de Storage: el original, solo
  si ninguna otra fila lo usa (sección 6.2.1), y, si el procesamiento no está publicado, el
  resultado.
- Si está publicado, el resultado se conserva porque es la imagen de la publicación, que
  mantiene su `imagenClave` y pierde el enlace al procesamiento.
- Los procesamientos de una misma foto comparten el original. Eliminar uno conserva el archivo
  mientras otra fila del grupo lo referencie, en cualquier estado y también si está publicada;
  el original se elimina junto con la última fila que lo usa. Saber si otra fila lo usa se
  decide en la misma transacción que borra la fila, con el grupo bloqueado, de modo que una
  solicitud con `originalDe` simultánea no puede quedar apuntando a un original ya eliminado.
- La fila se elimina primero, y en la misma sentencia se obtiene si estaba publicado; después se
  eliminan los archivos. Si Storage no responde en ese segundo paso, el procesamiento ya no
  existe, la respuesta sigue siendo 204 y los archivos quedan sin referencia: el backend lo
  registra como advertencia con sus claves. La eliminación continúa aunque la aplicación cierre la
  conexión.
- Un procesamiento en `aplicando` no se elimina: su solicitud sigue escribiendo en Storage y en
  la base de datos. Responde 409 `procesamiento_en_curso` sin cambiar nada y puede eliminarse
  cuando la solicitud termine. La condición forma parte de la misma sentencia que borra la fila,
  de modo que un procesamiento no puede eliminarse a mitad de su procesamiento.
- Las URL firmadas emitidas antes de la eliminación dejan de funcionar (400 o 404 de Storage). La
  red de distribución de Supabase puede seguir sirviendo unos instantes la copia en caché de un
  archivo que ya se había descargado con esa URL.
- 404 `no_encontrado` si no existe, es ajeno o el identificador no es un UUID.

## 7. Publicaciones

Esquema de una publicación ([regla 08](../frontend/reglas/08-datos-y-cache.md)):

```json
{
  "id": "", "autor": { "id": "", "usuario": "", "avatarUrl": null },
  "imagenUrl": "", "imagenClave": "", "filtro": "ups", "texto": "",
  "meGusta": 0, "meGustaMio": false, "comentarios": 0,
  "privada": false, "creada": "2026-11-25T15:04:05Z"
}
```

- `imagenUrl` es una URL firmada vigente una hora, que se firma de nuevo en cada consulta, e
  `imagenClave` es la ruta estable del resultado del procesamiento
  (`resultados/{usuario_id}/{id}.jpg`).
- `meGusta` y `comentarios` son los totales de la publicación y `meGustaMio` indica si el usuario
  del token le dio me gusta. `autor.avatarUrl` es `null` mientras el autor no tenga avatar.
- `creada` se expresa en UTC con precisión de segundos.
- Una publicación privada solo es visible para su autor. Para cualquier otro usuario es
  indistinguible de una inexistente (404).
- Un `id` de publicación que no es un UUID se trata como inexistente (404).

### `POST /publicaciones`

```json
{ "procesamientoId": "", "texto": "Atardecer en el campus", "privada": false }
```

- `procesamientoId` es obligatorio; si falta o no es un UUID, 422 `campo_invalido` con
  `campo: "procesamientoId"`.
- `texto` es opcional, hasta 500 caracteres Unicode contados después de eliminar los espacios
  exteriores; sin texto se guarda vacío. Uno más largo responde 422 `campo_invalido` con
  `campo: "texto"`. `privada` es opcional y vale `false` por defecto. Un campo con un tipo
  equivocado (por ejemplo, un número como `texto`) o un JSON mal formado responden 400
  `cuerpo_invalido`.
- El procesamiento debe pertenecer al usuario del token (404 `no_encontrado` en caso
  contrario, también cuando es de otro usuario y ya está publicado) y estar en `lista` (409
  `procesamiento_no_listo`). Si ya está publicado, 409 `ya_publicado`; dos solicitudes simultáneas
  sobre el mismo procesamiento crean una sola publicación y la otra responde 409 `ya_publicado`.
- La imagen de la publicación es el resultado del procesamiento; no se copia. El procesamiento
  y la publicación se relacionan uno a uno.
- Respuesta 201 con la publicación.

### `GET /publicaciones`

Inicio: publicaciones públicas de todos los usuarios, de la más nueva a la más antigua,
paginadas por cursor (sección 2, 10 elementos por defecto). Las privadas no aparecen en Inicio,
ni siquiera para su autor; se consultan en su perfil.

### `GET /usuarios/{id}/publicaciones`

Publicaciones de un usuario, de la más nueva a la más antigua, paginadas por cursor (sección 2,
18 elementos por defecto). Las privadas solo se incluyen cuando `id` es el usuario del token. Un
usuario sin publicaciones devuelve la lista vacía; uno que no existe o cuyo `id` no es un UUID,
404 `no_encontrado`.

### `GET /publicaciones/{id}`

404 `no_encontrado` si no existe o es privada y ajena.

### `PATCH /publicaciones/{id}`

```json
{ "texto": "Nuevo texto", "privada": true }
```

- Ambos campos son opcionales; al menos uno debe enviarse (422 `campo_invalido`, sin `campo`, si
  no llega ninguno). `texto` sigue las reglas de la creación; un texto vacío borra el anterior.
  Cualquier otro campo se ignora: la imagen y el filtro no se modifican.
- Solo el autor puede modificarla: 403 `prohibido` si es pública y ajena; 404 si es privada y
  ajena o no existe. En ambos casos la publicación no cambia.
- Respuesta 200 con la publicación actualizada. Al volverse privada, deja de aparecer en Inicio
  y en el perfil de otros usuarios, y deja de contarse en sus contadores
  ([sección 5](#5-perfiles)).

### `DELETE /publicaciones/{id}`

Solo el autor. Respuesta 204, sin cuerpo; 403 `prohibido` si es pública y ajena; 404 si es
privada y ajena o no existe. Se eliminan en cascada sus comentarios y me gusta.

- La fila se elimina primero, y en la misma sentencia se obtiene si el procesamiento de origen
  sigue existiendo; después se elimina el archivo.
- El archivo del resultado se elimina si el procesamiento de origen ya no existe (se eliminó del
  historial después de publicar); si existe, el archivo se conserva porque forma parte de su
  historial, y el procesamiento puede publicarse de nuevo.
- Si Storage no responde en el segundo paso, la publicación ya no existe, la respuesta sigue
  siendo 204 y el archivo queda sin referencia: el backend lo registra como advertencia con su
  clave. La eliminación continúa aunque la aplicación cierre la conexión.
- Las URL firmadas emitidas antes de eliminar el archivo dejan de funcionar; la red de
  distribución de Supabase puede seguir sirviendo unos instantes la copia en caché de una imagen
  que ya se había descargado con esa URL.

## 8. Me gusta y comentarios

Todas las rutas de esta sección exigen que la publicación exista y sea visible para el usuario del
token: una publicación privada ajena es indistinguible de una inexistente (404). Un `id` de
publicación o de comentario que no es un UUID se trata como inexistente (404). Si una publicación
pública pasa a privada, deja de admitir me gusta y comentarios de otros usuarios, y sus comentarios
dejan de ser visibles para ellos.

### `PUT /publicaciones/{id}/me-gusta` y `DELETE /publicaciones/{id}/me-gusta`

Dan y retiran el me gusta del usuario del token. Ambas son idempotentes: repetirlas no cambia
el resultado ni devuelve un error. El autor puede dar me gusta a sus propias publicaciones, también
a las privadas.

```json
{ "publicacionId": "", "meGusta": 12, "meGustaMio": true }
```

- `meGusta` es el total de la publicación después de la operación y siempre es coherente con
  `meGustaMio`, que es `true` tras `PUT` y `false` tras `DELETE`: el total se calcula con los me gusta
  de los demás usuarios más el del propio usuario cuando corresponde, de modo que también lo es en la
  respuesta de una solicitud simultánea de la misma cuenta.
- Respuesta 200. 404 `no_encontrado` si la publicación no existe o no es visible.
- Los contadores `meGusta` y `meGustaMio` de la publicación (secciones 7 y 5) reflejan el cambio en
  la consulta siguiente. Dos solicitudes simultáneas del mismo usuario dejan un solo me gusta.

### `GET /publicaciones/{id}/comentarios`

Paginados del más antiguo al más nuevo (sección 2, 20 elementos por defecto; el orden es por fecha
de creación y después por id, ascendente), con el esquema:

```json
{ "id": "", "autor": { "id": "", "usuario": "", "avatarUrl": null }, "texto": "", "creado": "" }
```

- `creado` se expresa en UTC con precisión de segundos.
- Una publicación visible sin comentarios devuelve la lista vacía (`hayMas: false`,
  `siguienteCursor: null`); una que no existe o no es visible, 404 `no_encontrado`.
- Un límite fuera de rango o un cursor inválido responden 422 `campo_invalido`.

### `POST /publicaciones/{id}/comentarios`

```json
{ "texto": "Muy buena foto" }
```

- `texto`: de 1 a 300 caracteres Unicode, sin contar los espacios exteriores, que se eliminan antes
  de validar y de guardar. Falta, vacío, solo con espacios o más largo de 300 caracteres: 422
  `campo_invalido` con `campo: "texto"`. Un tipo equivocado (por ejemplo, un número como `texto`) o
  un JSON mal formado responden 400 `cuerpo_invalido`.
- Respuesta 201 con el comentario. 404 `no_encontrado` si la publicación no existe o no es visible.
- Los comentarios no se editan. El contador `comentarios` de la publicación se incrementa.

### `DELETE /comentarios/{id}`

Puede eliminarlo el autor del comentario o el autor de la publicación. Respuesta 204, sin cuerpo;
403 `prohibido` para otro usuario que puede ver la publicación (el comentario no cambia); 404
`no_encontrado` si el comentario no existe, ya se eliminó o su publicación no es visible para el
usuario. Dos solicitudes simultáneas sobre el mismo comentario responden 204 la primera y 404 la
otra. El contador `comentarios` de la publicación disminuye.

### Eventos

Cada me gusta o comentario que cambia en la base de datos pasa por un único punto del backend
antes de responder, desde el cual se difunden los eventos de la sección 10. Un me gusta repetido o
retirado cuando no existía no cambia nada y no genera evento. El total de comentarios de un evento
se consulta después de confirmar el cambio, de modo que incluye los cambios simultáneos ya
confirmados.

## 9. Seguidores

| Ruta | Uso | Respuesta |
|---|---|---|
| `PUT /usuarios/{id}/seguir` | Seguir a un usuario; idempotente | 200 con el perfil seguido |
| `DELETE /usuarios/{id}/seguir` | Dejar de seguir; idempotente | 200 con el perfil |
| `GET /usuarios/{id}/seguidores` | Seguidores de un usuario, paginados, con el esquema `perfil` sin `correo` | Solo si `id` es el usuario del token; en otro caso 403 `prohibido` |
| `GET /yo/seguidos` | Perfiles que sigue el usuario del token, paginados | 200 |

- Seguirse a sí mismo, o dejar de seguirse, responde 422 `campo_invalido` con `campo: "id"`.
- 404 `no_encontrado` si el usuario no existe o `id` no es un UUID.
- Repetir `PUT` o `DELETE` no cambia el resultado ni devuelve un error: dejar de seguir a quien no
  se seguía también responde 200.
- Las respuestas de `PUT` y `DELETE` usan el esquema `perfil` de la sección 5 sin `correo`. El total
  `seguidores` siempre es coherente con `loSigo`, que es `true` tras `PUT` y `false` tras `DELETE`:
  se calcula con los seguidores distintos del usuario del token más él mismo cuando corresponde, de
  modo que también lo es en la respuesta de una solicitud simultánea de la misma cuenta. Dos
  solicitudes simultáneas del mismo usuario dejan una sola relación, y el perfil (`GET /usuarios/{id}`)
  refleja el cambio en la consulta siguiente.
- `GET /usuarios/{id}/seguidores` valida primero la propiedad: 403 `prohibido` para cualquier
  `id` que no sea el del usuario del token, exista o no, de modo que la respuesta no revela qué
  cuentas existen; un `id` que no es un UUID responde 404. `GET /yo/seguidos` y la lista de seguidores
  devuelven elementos con el esquema `perfil` sin `correo`; `publicaciones` y `meGusta` cuentan solo
  las publicaciones públicas, y `loSigo` indica si el usuario del token sigue a ese perfil.
- Ambas listas se ordenan de la relación más reciente a la más antigua, con 20 elementos por
  defecto, y siguen la paginación de la sección 2. El cursor identifica la relación por su fecha y
  por el identificador del perfil de la lista.

## 10. Tiempo real

### `GET /eventos`

Flujo `text/event-stream` (Server-Sent Events) con los cambios de me gusta y comentarios y con las
publicaciones públicas nuevas. Exige
el token en la cabecera `Authorization`, igual que el resto de las rutas.

```
event: me_gusta
data: {"publicacionId": "", "meGusta": 12}

event: comentario_nuevo
data: {"publicacionId": "", "comentarios": 5, "comentario": { "id": "", "autor": {}, "texto": "", "creado": "" }}

event: comentario_eliminado
data: {"publicacionId": "", "comentarios": 4, "comentarioId": ""}

event: publicacion_nueva
data: {"publicacionId": "", "autorId": ""}
```

- Al abrir la conexión se envía un comentario SSE (`: conectado`). Cuando el cliente lo recibe, la
  suscripción ya está activa y recibirá los cambios posteriores.
- Cada usuario recibe solo los eventos de publicaciones que puede ver: los de una publicación
  privada llegan únicamente a su autor, y los de una pública, a cualquier usuario con sesión,
  incluido quien provocó el cambio (`publicacion_nueva` es la excepción: no llega a su autor). Cada evento lleva la visibilidad que tenía la publicación al
  emitirse, de modo que el filtro no consulta la base de datos. Si una publicación pasa a privada,
  los eventos posteriores solo llegan a su autor y, si vuelve a ser pública, los de ese periodo no
  se reenvían.
- Una conexión que no consume los eventos (por ejemplo, por una red lenta) retiene como máximo 256 y,
  al superarlos, descarta los más antiguos; un evento retenido más de 5 segundos tampoco se
  entrega. Así, un cliente lento no recibe cambios de una publicación que pudo dejar de ser visible
  entre tanto. Un evento que ya se entregó al sistema operativo no puede retirarse.
- `publicacion_nueva` se emite una vez cuando `POST /publicaciones` crea una publicación pública,
  después de confirmarla en la base. Solo lleva `publicacionId` y `autorId`: la aplicación consulta
  la publicación con `GET /publicaciones/{id}` cuando la necesita. No se emite para una publicación
  privada, ni al editar o eliminar una publicación, ni al cambiar su privacidad a pública. No se
  entrega al propio autor, que ya recibe la publicación en la respuesta de la creación, y sí a los
  demás usuarios conectados.
- El evento `me_gusta` no incluye `meGustaMio`, porque depende de quien recibe el evento; la
  aplicación conserva su propio valor.
- Repetir un me gusta, o retirar uno que no existe, no genera evento.
- Cada 25 segundos se envía un comentario SSE de mantenimiento (`: mantenimiento`) para que la
  conexión no se cierre por inactividad.
- El token se valida al abrir la conexión. Una conexión abierta no se cierra cuando el token
  caduca; la aplicación reconecta con un token vigente cuando la conexión se cierra.
- Cerrar la conexión del cliente libera su suscripción. Al ordenarse la detención del backend, las
  conexiones abiertas se cierran con normalidad antes de que empiece la espera del apagado ordenado
  del servidor; esa espera no depende de que los clientes se desconecten.
- La aplicación reconecta con espera creciente cuando la conexión se cierra. Los eventos
  ocurridos durante la desconexión no se reenvían; la aplicación recarga los datos visibles al
  reconectar.
- Respuestas de error: 401 `no_autenticado` sin token o con un token inválido; 405
  `metodo_no_permitido` para un método distinto de `GET`; 406 si el cliente no acepta
  `text/event-stream`.
- Los eventos se distribuyen en memoria dentro de una sola instancia del backend; varias
  instancias requerirían un intermediario de mensajes, fuera del alcance actual.

## 11. Resumen de rutas

| Método | Ruta | Acceso |
|---|---|---|
| GET | `/salud` | Pública |
| GET | `/usuarios/disponible` | Pública |
| GET, PATCH | `/yo` | Token |
| PUT | `/yo/avatar` | Token |
| GET | `/yo/seguidos` | Token |
| GET | `/usuarios/{id}` | Token |
| GET | `/usuarios/{id}/publicaciones` | Token |
| GET | `/usuarios/{id}/seguidores` | Token, solo el propio |
| PUT, DELETE | `/usuarios/{id}/seguir` | Token |
| GET | `/filtros` | Token |
| POST | `/procesamientos` | Token |
| GET | `/historial` | Token |
| GET | `/historial/fotos` | Token |
| GET, DELETE | `/procesamientos/{id}` | Token, solo el propietario |
| GET | `/procesamientos/{id}/foto` | Token, solo el propietario |
| GET | `/procesamientos/{id}/metricas` | Token, solo el propietario |
| GET, POST | `/publicaciones` | Token |
| GET, PATCH, DELETE | `/publicaciones/{id}` | Token; modificar y eliminar, solo el autor |
| PUT, DELETE | `/publicaciones/{id}/me-gusta` | Token |
| GET, POST | `/publicaciones/{id}/comentarios` | Token |
| DELETE | `/comentarios/{id}` | Token, autor del comentario o de la publicación |
| GET | `/eventos` | Token |

La eliminación de la cuenta no forma parte de la API: **No implementado**.
