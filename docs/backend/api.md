# API REST del backend

Esta página explica cómo se llama a la API del backend de UPSGlam: la ruta base, la autenticación,
el formato de los datos, los errores y la paginación. Las rutas de cada área están en tres páginas:

| Página | Contenido |
|---|---|
| [api-perfiles.md](api-perfiles.md) | Perfil propio, perfiles ajenos, disponibilidad de nombre de usuario y publicaciones |
| [api-procesamientos.md](api-procesamientos.md) | Catálogo de filtros, aplicar un filtro, historial, métricas y eliminación |
| [api-social.md](api-social.md) | Me gusta, comentarios, seguidores y el flujo de eventos en tiempo real |

El registro, el inicio de sesión y el cierre de sesión no pasan por la API: la aplicación los hace
directamente con Supabase Auth. La eliminación de la cuenta no está implementada.

## 1. Ruta base

Todas las rutas cuelgan de `/api`. Con el servidor en `<servidor>` escuchando en el puerto 8080, la
base es `http://<servidor>:8080/api`. En las páginas de la API las rutas se escriben sin esa base:
`GET /yo` es `GET http://<servidor>:8080/api/yo`.

La aplicación recibe esa misma base al compilarse, en la variable `API_URL`
([configuración](configuracion.md#aplicación-móvil)).

## 2. Formato de los datos

- **JSON en UTF-8.** Los nombres de campo van en `camelCase`. Las peticiones con cuerpo son JSON,
  salvo la subida de archivos, que usa `multipart/form-data`.
- **Tipos estrictos.** Un campo con un tipo distinto del esperado, por ejemplo un número donde se
  espera texto, responde `400 cuerpo_invalido`. No se convierte en silencio.
- **Fechas.** ISO 8601 en UTC con precisión de segundos, por ejemplo `2026-12-06T15:04:05Z`.
- **Identificadores.** UUID en forma de texto. Un identificador en la ruta que no es un UUID se trata
  como un recurso inexistente y responde `404 no_encontrado`.
- **Imágenes.** La API nunca devuelve bytes de imagen. Cada imagen aparece en dos campos:
  - `...Url` (por ejemplo `imagenUrl`, `resultadoUrl`): URL firmada de Supabase Storage, válida una
    hora. Se firma de nuevo en cada consulta, así que no conviene guardarla.
  - `...Clave` (por ejemplo `imagenClave`, `resultadoClave`): ruta estable del archivo, por ejemplo
    `resultados/{usuario}/{id}.jpg`. La aplicación la usa como clave de caché.
  - Los avatares son la excepción: `avatarUrl` es una URL pública, sin firma.
- **Formatos de imagen.** Se admiten JPG, PNG y WEBP. El formato se determina por los primeros bytes
  del archivo, no por su extensión ni por el tipo MIME que envía el cliente.

## 3. Autenticación

Toda ruta, salvo las dos públicas indicadas abajo, exige el token de acceso que Supabase Auth emite al
iniciar sesión:

```
GET /api/yo
Authorization: Bearer eyJhbGciOiJFUzI1NiIs...
```

El backend valida el token antes de llegar a cualquier controlador:

- La firma ES256, con las claves públicas del conjunto JWKS de Supabase.
- El emisor (`iss`), que debe ser el configurado.
- La vigencia del token.
- La audiencia (`aud`), que debe incluir `authenticated`.
- Que exista el claim `sub`.

El claim **`sub`** es el identificador del usuario. Es el mismo UUID que `id` en `auth.users` y en
`perfiles`. Es el único dato que identifica a quien actúa: ninguna ruta ni ningún cuerpo puede
cambiarlo. En rutas como `GET /usuarios/{id}`, el `id` de la ruta indica el recurso que se consulta,
no al usuario que hace la petición.

Las rutas públicas son solo estas dos:

| Ruta | Motivo |
|---|---|
| `GET /api/salud` | Comprobación de estado del servidor |
| `GET /api/usuarios/disponible` | Comprobar un nombre de usuario antes de tener sesión |

Sin token, con un token caducado o con una firma, un emisor o una audiencia que no corresponden,
la respuesta es `401 no_autenticado`. El detalle de la configuración está en
[seguridad.md](seguridad.md).

## 4. Errores

Toda respuesta de error usa `application/problem+json` (RFC 9457), con un campo adicional `codigo`.
Este es un error de validación de un dato concreto:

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

| Campo | Significado |
|---|---|
| `status` | Código HTTP de la respuesta |
| `codigo` | Código estable en `snake_case`. La aplicación decide qué mostrar con él |
| `detail` | Mensaje en español pensado para mostrarse. Puede cambiar de redacción, así que no se usa para decidir |
| `instance` | Ruta de la petición que falló |
| `campo` | Nombre del dato de la petición que no cumple lo exigido: el campo JSON o el nombre de la parte multipart. Solo aparece cuando el error corresponde a un dato concreto |
| `procesamientoId` | Solo en `POST /api/procesamientos`, cuando la solicitud ya quedó registrada en el historial. Ver [api-procesamientos.md](api-procesamientos.md) |

Un mismo código HTTP puede tener distintos `codigo`. Por eso la aplicación decide por `codigo`, y el
estado HTTP sirve como respaldo cuando el código no se reconoce.

Códigos generales, válidos en toda la API:

| HTTP | `codigo` | Cuándo |
|---|---|---|
| 400 | `cuerpo_invalido` | JSON mal formado, un campo con tipo equivocado o una parte multipart que falta o no es un archivo |
| 401 | `no_autenticado` | Sin token, token caducado o con firma, emisor o audiencia no válidos |
| 403 | `prohibido` | El recurso es visible, pero la operación corresponde a otro usuario |
| 404 | `no_encontrado` | El recurso no existe, es privado y de otro usuario, o el identificador no es un UUID. También, una ruta inexistente |
| 405 | `metodo_no_permitido` | El método HTTP no existe en esa ruta |
| 406 | `no_aceptable` | La ruta no puede responder en el formato pedido en la cabecera `Accept` |
| 413 | `archivo_muy_grande` | El archivo supera el límite de su ruta: 25 MB para imágenes de procesamiento y 2 MB para el avatar |
| 415 | `formato_no_admitido` | El contenido no es JPG, PNG ni WEBP, o la petición no es `multipart/form-data` en una ruta que lo exige |
| 422 | `campo_invalido` | Un dato no cumple lo exigido (longitud, rango, formato). `campo` indica cuál |
| 500 | `error_interno` | Falla inesperada. La respuesta no incluye detalles internos |
| 502 | `storage_no_disponible` | Supabase Storage rechazó la operación o no respondió |

Los códigos propios de cada ruta, como `ya_publicado` o `parametro_invalido`, están al final de cada
página de la API.

## 5. Paginación por cursor

Las listas largas se piden por páginas con dos parámetros de consulta:

| Parámetro | Obligatorio | Descripción |
|---|---|---|
| `limite` | No | Elementos por página, un entero de 1 a 50. Si se omite, cada lista usa su valor por defecto |
| `cursor` | No | Posición de la página siguiente. La primera página se pide sin `cursor` |

```
GET /api/publicaciones?limite=10
GET /api/publicaciones?limite=10&cursor=MjAyNi0xMi0wNVQxODozMDowMFp8NWIxZDJlN2EtM2M0Zi00ZThhLTliN2QtMmY2YTFjMGU5ZDEx
```

La respuesta tiene siempre la misma forma:

```json
{
  "elementos": [ { "id": "5b1d2e7a-3c4f-4e8a-9b7d-2f6a1c0e9d11" } ],
  "siguienteCursor": "MjAyNi0xMi0wNVQxODozMDowMFp8NWIxZDJlN2EtM2M0Zi00ZThhLTliN2QtMmY2YTFjMGU5ZDEx",
  "hayMas": true
}
```

- `elementos` tiene el esquema de su lista. En el ejemplo se muestra solo el `id`.
- Para pedir la página siguiente, se envía `siguienteCursor` como `cursor`.
- `siguienteCursor` y `hayMas` valen `null` y `false` cuando ya no quedan elementos.
- El cursor es opaco. Codifica la fecha y el identificador del último elemento entregado, así que la
  aplicación no debe interpretarlo. Como es una posición y no un número de página, un elemento nuevo
  que aparezca entre dos páginas no repite ni salta elementos de las páginas siguientes.
- Un `limite` fuera de rango o que no es un entero, y un `cursor` que no se puede decodificar,
  responden `422 campo_invalido` con `campo` igual a `limite` o `cursor`.
- Un `cursor` vacío equivale a no enviarlo.

Límites por defecto y orden de cada lista:

| Lista | Ruta | Límite por defecto | Orden |
|---|---|---|---|
| Inicio | `GET /api/publicaciones` | 10 | Más nueva primero |
| Publicaciones de un usuario | `GET /api/usuarios/{id}/publicaciones` | 18 | Más nueva primero |
| Comentarios | `GET /api/publicaciones/{id}/comentarios` | 20 | Más antiguo primero |
| Historial | `GET /api/historial` | 15 | Más nuevo primero |
| Historial por foto | `GET /api/historial/fotos` | 10 fotos | Por el procesamiento más reciente de cada foto |
| Seguidores | `GET /api/usuarios/{id}/seguidores` | 20 | Relación más reciente primero |
| Seguidos | `GET /api/yo/seguidos` | 20 | Relación más reciente primero |

En el historial por foto, el límite cuenta fotos, no procesamientos: cada foto llega completa con todos
sus procesamientos.

## 6. Salud del servicio

### `GET /api/salud`

Pública. Sirve para comprobar si el backend responde y si sus dependencias están disponibles. La usa la
comprobación de salud de Docker Compose ([configuración](configuracion.md#ejecución-con-docker-compose)).

```json
{ "estado": "ok", "baseDeDatos": "ok", "gpu": "no_disponible" }
```

| Campo | Valores | Significado |
|---|---|---|
| `estado` | `ok` o `no_disponible` | `ok` solo si la base de datos responde |
| `baseDeDatos` | `ok` o `no_disponible` | Resultado de una consulta sencilla a PostgreSQL, con 3 segundos de plazo |
| `gpu` | `ok` o `no_disponible` | `ok` si el servicio de GPU responde con un estado 2xx en 3 segundos o menos |

- Responde **200** cuando `estado` es `ok` y **503** en caso contrario. El cuerpo tiene la misma forma
  en los dos casos.
- La GPU no afecta a `estado`. Sin GPU, las funciones sociales y el historial siguen disponibles, y el
  problema solo se refleja en `gpu`.

## 7. Índice

- [Perfiles y publicaciones](api-perfiles.md): perfil propio y ajeno, avatar, nombre de usuario,
  publicar, editar, eliminar y el Inicio.
- [Procesamientos e historial](api-procesamientos.md): catálogo de filtros, aplicar un filtro sobre
  una foto nueva o una ya subida, historial, métricas de GPU y eliminación.
- [Me gusta, comentarios, seguidores y tiempo real](api-social.md): interacciones sociales y el flujo
  de eventos `GET /api/eventos`.

Documentos relacionados: [arquitectura](arquitectura.md) (cómo se procesa una solicitud),
[seguridad](seguridad.md) (validación de tokens y propiedad de los datos) y
[configuración](configuracion.md) (variables y ejecución).
