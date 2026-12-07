# API social y de tiempo real

Rutas de me gusta, comentarios y seguidores, y el flujo de eventos `GET /api/eventos`. Lo
común a toda la API está en [api.md](api.md). Las rutas se escriben sin la base `/api`.

Una publicación privada es invisible para cualquier usuario que no sea su autor. Por eso, todas las
rutas de esta página que reciben `{id}` de una publicación responden `404 no_encontrado` si la publicación
no existe o es privada y ajena. Un `id` que no es un UUID también responde 404.

## 1. Me gusta

### `PUT /api/publicaciones/{id}/me-gusta`
### `DELETE /api/publicaciones/{id}/me-gusta`

`PUT` da el me gusta del usuario del token y `DELETE` lo retira. Responden `200` con el estado de la
publicación:

```json
{ "publicacionId": "5b1d2e7a-3c4f-4e8a-9b7d-2f6a1c0e9d11", "meGusta": 13, "meGustaMio": true }
```

| Campo | Significado |
|---|---|
| `publicacionId` | Publicación afectada |
| `meGusta` | Total de me gusta de la publicación después de la operación |
| `meGustaMio` | `true` tras `PUT` y `false` tras `DELETE` |

- Las dos rutas son idempotentes. Repetir un `PUT` o un `DELETE` no cambia nada y responde `200`.
- El autor puede dar me gusta a sus propias publicaciones, también a las privadas.
- Dos solicitudes simultáneas del mismo usuario dejan un solo me gusta.

## 2. Comentarios

### `GET /api/publicaciones/{id}/comentarios`

Comentarios de una publicación, del más antiguo al más nuevo, con `limite` y `cursor`. Cada elemento:

```json
{
  "id": "9e8d7c6b-5a4f-4e3d-8c2b-1a0f9e8d7c6b",
  "autor": { "id": "3f2e1d0c-9b8a-4f7e-6d5c-4b3a2f1e0d9c", "usuario": "luis_m", "avatarUrl": null },
  "texto": "Muy buena foto",
  "creado": "2026-12-06T10:15:00Z"
}
```

- Una publicación visible sin comentarios devuelve una lista vacía, con `hayMas` en `false`.
- Si la publicación pasa a privada, sus comentarios dejan de verse para los demás usuarios.

### `POST /api/publicaciones/{id}/comentarios`

Agrega un comentario. Responde `201` con el comentario creado.

```json
{ "texto": "Muy buena foto" }
```

- `texto` debe tener de 1 a 300 caracteres, contados en Unicode, sin los espacios de los extremos. Un
  texto que falta, que queda vacío tras quitar los espacios o que supera 300 caracteres responde
  `422 campo_invalido` con `campo` igual a `texto`.
- Un tipo equivocado, como un número en lugar de texto, responde `400 cuerpo_invalido`.
- Los comentarios no se editan.

### `DELETE /api/comentarios/{id}`

Elimina un comentario. Pueden hacerlo su autor y el autor de la publicación. Responde `204` sin cuerpo.

- Un usuario que ve la publicación, pero no es ninguno de esos dos, recibe `403 prohibido`. El comentario
  no cambia.
- Si el comentario no existe, ya se eliminó o su publicación no es visible, responde `404 no_encontrado`.
- Dos solicitudes simultáneas para el mismo comentario: la primera responde `204` y la otra `404`.

## 3. Seguidores

Estas rutas usan el esquema de perfil de [api-perfiles.md](api-perfiles.md) sin `correo`.

### `PUT /api/usuarios/{id}/seguir`
### `DELETE /api/usuarios/{id}/seguir`

`PUT` hace que el usuario del token siga al de `{id}`, y `DELETE` deja de seguirlo. Ambas responden `200`
con el perfil seguido, con `loSigo` igual a `true` tras `PUT` y `false` tras `DELETE`. Son idempotentes:
dejar de seguir a quien no se seguía también responde `200`.

- Seguirse a uno mismo responde `422 campo_invalido` con `campo` igual a `id`.
- Un usuario que no existe, o un `id` que no es un UUID, responde `404 no_encontrado`.

### `GET /api/usuarios/{id}/seguidores`

Lista quién sigue a un usuario, de la relación más reciente a la más antigua, con `limite` y `cursor`.

- Solo se puede consultar la lista propia. Si `id` es de otra cuenta, responde `403 prohibido`, exista o
  no esa cuenta, de modo que la respuesta no revela qué cuentas existen.
- Un `id` que no es un UUID responde `404 no_encontrado`.

### `GET /api/yo/seguidos`

Lista a quién sigue el usuario del token, de la relación más reciente a la más antigua, con `limite` y
`cursor`.

En ambas listas, `publicaciones` y `meGusta` cuentan solo las publicaciones públicas, como en cualquier
perfil ajeno. `loSigo` indica si el usuario del token sigue a cada perfil.

## 4. Eventos en tiempo real

### `GET /api/eventos`

Abre una conexión de Server-Sent Events (`text/event-stream`). Por ella llegan los cambios de me gusta y de
comentarios que el usuario puede ver, y las publicaciones públicas nuevas de otros usuarios. La conexión
se mantiene abierta hasta que el cliente la cierra o el servidor se detiene.

```
Authorization: Bearer <token>
Accept: text/event-stream
```

Así es un fragmento del flujo:

```
: conectado

event: me_gusta
data: {"publicacionId":"5b1d2e7a-3c4f-4e8a-9b7d-2f6a1c0e9d11","meGusta":13}

event: comentario_nuevo
data: {"publicacionId":"5b1d2e7a-3c4f-4e8a-9b7d-2f6a1c0e9d11","comentarios":4,"comentario":{"id":"9e8d7c6b-5a4f-4e3d-8c2b-1a0f9e8d7c6b","autor":{"id":"3f2e1d0c-9b8a-4f7e-6d5c-4b3a2f1e0d9c","usuario":"luis_m","avatarUrl":null},"texto":"Muy buena foto","creado":"2026-12-06T10:15:00Z"}}

event: comentario_eliminado
data: {"publicacionId":"5b1d2e7a-3c4f-4e8a-9b7d-2f6a1c0e9d11","comentarios":3,"comentarioId":"9e8d7c6b-5a4f-4e3d-8c2b-1a0f9e8d7c6b"}

event: publicacion_nueva
data: {"publicacionId":"c4d3e2f1-0a9b-4c8d-9e7f-6a5b4c3d2e1f","autorId":"7c9e6679-7425-40de-944b-e07fc1f90ae7"}

: mantenimiento
```

Cada línea `data` es un objeto JSON en una sola línea. Los nombres de evento y sus datos son:

| Evento | Cuándo | `data` | Llega a |
|---|---|---|---|
| `me_gusta` | El total de me gusta de una publicación cambia | `publicacionId`, `meGusta` | Si la publicación es pública, a todos los usuarios conectados, incluido quien dio el me gusta. Si es privada, solo a su autor |
| `comentario_nuevo` | Se agrega un comentario | `publicacionId`, `comentarios` (total), `comentario` (con el esquema de la sección 2) | Igual que `me_gusta` |
| `comentario_eliminado` | Se elimina un comentario | `publicacionId`, `comentarios` (total), `comentarioId` | Igual que `me_gusta` |
| `publicacion_nueva` | Se crea una publicación pública | `publicacionId`, `autorId` | A todos los usuarios conectados, excepto a su autor |

Cómo se entregan los eventos:

- Un me gusta repetido, o uno que se retira cuando no existía, no genera evento.
- `me_gusta` no incluye `meGustaMio`, porque depende de quien recibe el evento. La aplicación conserva
  su propio valor.
- No hay eventos al editar, eliminar o cambiar la privacidad de una publicación. Un cambio de privacidad
  afecta a los eventos siguientes: después de pasar a privada, sus eventos solo llegan a su autor.
- Los eventos ocurridos antes de abrir la conexión no se reenvían, ni tampoco los ocurridos mientras
  estaba cerrada.

Las líneas que empiezan por `:` son comentarios SSE. No son eventos, y los clientes SSE las ignoran:

- `: conectado` llega al abrir la conexión. Cuando el cliente lo recibe, la suscripción ya está activa.
- `: mantenimiento` llega cada 25 segundos, para que la conexión no se cierre por inactividad.

Límites y comportamiento ante desconexiones:

- Cada conexión retiene como máximo 256 eventos mientras el cliente no los lee. Al superar ese número,
  descarta los más antiguos.
- Un evento que espera más de 5 segundos sin entregarse se descarta. Así, un cliente lento no recibe
  cambios de publicaciones que pudieron dejar de ser visibles mientras tanto.
- Cerrar la conexión libera su suscripción. Al reconectar no hay reenvío: la aplicación debe recargar los
  datos que muestra.
- El token se valida solo al abrir la conexión. Si caduca mientras la conexión está abierta, la conexión
  sigue activa, y la aplicación debe reconectar con un token vigente cuando la conexión se cierre.
- Cuando el servidor empieza a detenerse, cierra todas las conexiones de eventos antes de su apagado
  ordenado.
- Los eventos viven en memoria dentro de una sola instancia del backend. Con varias instancias, los eventos
  no llegarían a todos los clientes.

Errores de la conexión:

| HTTP | `codigo` | Cuándo |
|---|---|---|
| 401 | `no_autenticado` | Sin token o con un token no válido |
| 405 | `metodo_no_permitido` | Un método distinto de `GET` |
| 406 | `no_aceptable` | El cliente no acepta `text/event-stream` |

## 5. Errores de las rutas sociales

| HTTP | `codigo` | Ruta | Cuándo |
|---|---|---|---|
| 403 | `prohibido` | `DELETE /api/comentarios/{id}` | El comentario es visible, pero el usuario no es su autor ni el de la publicación |
| 403 | `prohibido` | `GET /api/usuarios/{id}/seguidores` | `id` no es el del usuario del token |
| 404 | `no_encontrado` | Me gusta, comentarios y seguir | La publicación, el comentario o el usuario no existe, no es visible o `id` no es un UUID |
| 422 | `campo_invalido` | `POST /api/publicaciones/{id}/comentarios` | El texto falta, está vacío, supera 300 caracteres o tiene un carácter nulo. `campo` es `texto` |
| 422 | `campo_invalido` | `PUT` y `DELETE /api/usuarios/{id}/seguir` | Seguirse a uno mismo. `campo` es `id` |
| 422 | `campo_invalido` | Las listas de esta página | `limite` o `cursor` no válidos |
| 400 | `cuerpo_invalido` | `POST /api/publicaciones/{id}/comentarios` | JSON mal formado o `texto` con tipo equivocado |
