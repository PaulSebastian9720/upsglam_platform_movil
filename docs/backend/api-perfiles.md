# API de perfiles y publicaciones

Rutas de los perfiles de usuario y de las publicaciones. Lo común a toda la API (token, errores,
paginación y formatos) está en [api.md](api.md). Las rutas se escriben sin la base `/api`.

## 1. Perfiles

Un perfil tiene la misma forma en todas las respuestas. Los campos que solo aparecen en el perfil
propio se indican en la tabla.

```json
{
  "id": "7c9e6679-7425-40de-944b-e07fc1f90ae7",
  "usuario": "ana_perez",
  "nombre": "Ana Pérez",
  "correo": "ana@ejemplo.com",
  "descripcion": "Fotografía y filtros",
  "avatarUrl": "https://<proyecto>.supabase.co/storage/v1/object/public/avatares/7c9e6679-7425-40de-944b-e07fc1f90ae7/0a1b2c3d.jpg",
  "publicaciones": 4,
  "meGusta": 12,
  "seguidores": 3,
  "loSigo": false
}
```

| Campo | Significado |
|---|---|
| `id` | UUID del usuario, igual al `sub` de su token |
| `usuario` | Nombre de usuario. No se puede cambiar |
| `nombre` | Nombre completo, de 3 a 60 caracteres |
| `correo` | Solo en el perfil propio. Los perfiles ajenos no lo incluyen |
| `descripcion` | Texto libre de hasta 150 caracteres |
| `avatarUrl` | URL pública del avatar, o `null` mientras no se haya subido uno |
| `publicaciones` | Número de publicaciones visibles para quien consulta. En el perfil propio cuentan también las privadas |
| `meGusta` | Me gusta recibidos en esas mismas publicaciones |
| `seguidores` | Número de personas que siguen al usuario |
| `loSigo` | Si el usuario del token sigue a este perfil. Siempre `false` en el perfil propio |

Los perfiles de las listas de seguidores y seguidos (ver [api-social.md](api-social.md)) usan este mismo
esquema sin `correo`.

### 1.1 Disponibilidad de un nombre de usuario

### `GET /api/usuarios/disponible?usuario={nombre}`

Pública, porque se usa antes de tener sesión. Indica si un nombre de usuario puede registrarse.

```json
{ "usuario": "ana_perez", "disponible": false }
```

- La comparación no distingue mayúsculas: si existe `ana_perez`, `Ana_Perez` no está disponible.
- El nombre debe tener de 3 a 20 caracteres, solo letras, números, punto y guion bajo. Si no
  cumple, o si falta el parámetro, responde `422 campo_invalido` con `campo` igual a `usuario`.

### 1.2 Perfil propio

### `GET /api/yo`

Devuelve el perfil del usuario del token, con `correo`. Responde `200`.

Si la cuenta no tiene perfil, responde `404 no_encontrado`.

### `PATCH /api/yo`

Cambia el nombre y la descripción. Ambos campos son opcionales, pero hay que enviar al menos uno:

```json
{ "nombre": "Ana Pérez", "descripcion": "Fotografía y filtros" }
```

| Campo | Condición |
|---|---|
| `nombre` | De 3 a 60 caracteres. Los espacios de los extremos se quitan antes de contar |
| `descripcion` | Hasta 150 caracteres. Enviar un texto vacío borra la descripción anterior |

- Se cuentan caracteres Unicode, igual que en la base de datos.
- Enviar `usuario` o `correo` responde `422 campo_invalido` con ese `campo`. No se ignoran en silencio.
- Un cuerpo sin `nombre` ni `descripcion` responde `422 campo_invalido` sin `campo`.
- Responde `200` con el perfil propio ya actualizado.

### `PUT /api/yo/avatar`

Sube un avatar. Es una petición `multipart/form-data` con una única parte, `imagen`:

```
curl -X PUT "http://<servidor>:8080/api/yo/avatar" \
  -H "Authorization: Bearer <token>" \
  -F "imagen=@avatar.jpg"
```

- La imagen debe ser JPG, PNG o WEBP, de hasta 2 MB. Un archivo vacío o de otro formato responde
  `415 formato_no_admitido`. Uno que pesa más de 2 MB responde `413 archivo_muy_grande`.
- Sin la parte `imagen`, o con `imagen` como campo de texto en lugar de archivo, responde
  `400 cuerpo_invalido`.
- Si el cuerpo no es `multipart/form-data`, responde `415 formato_no_admitido`.
- Antes de subir nada, se comprueban el tamaño y el formato.
- El archivo se guarda con un nombre nuevo en la carpeta del usuario, `avatares/{id}/{nombre}.{ext}`.
  Después se actualiza `avatarUrl` y se borra el avatar anterior.
- Si Storage rechaza la subida o no responde, responde `502 storage_no_disponible` y el perfil no cambia.
- Si el avatar anterior no se puede borrar, el cambio se mantiene. El archivo anterior queda en el
  bucket y el fallo se registra en el servidor.
- Responde `200` con el perfil propio. La red de distribución de Supabase puede seguir sirviendo unos
  minutos la imagen anterior desde su caché.

## 2. Perfiles ajenos

### `GET /api/usuarios/{id}`

Devuelve el perfil de cualquier usuario, sin `correo`. En `publicaciones` y `meGusta` solo cuentan las
publicaciones públicas, y `loSigo` indica si el usuario del token sigue a ese perfil.

- Responde `404 no_encontrado` si el usuario no existe o si `id` no es un UUID.

## 3. Publicaciones

Una publicación es el resultado de un procesamiento que su autor decide compartir. La imagen de la
publicación es ese mismo resultado: no se copia. Cada procesamiento tiene como mucho una publicación.

```json
{
  "id": "5b1d2e7a-3c4f-4e8a-9b7d-2f6a1c0e9d11",
  "autor": { "id": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "usuario": "ana_perez", "avatarUrl": null },
  "imagenUrl": "https://<proyecto>.supabase.co/storage/v1/object/sign/resultados/7c9e6679-7425-40de-944b-e07fc1f90ae7/0a1b2c3d.jpg?token=...",
  "imagenClave": "resultados/7c9e6679-7425-40de-944b-e07fc1f90ae7/0a1b2c3d.jpg",
  "filtro": "ups",
  "texto": "Atardecer en el campus",
  "meGusta": 12,
  "meGustaMio": false,
  "comentarios": 3,
  "privada": false,
  "creada": "2026-12-05T18:30:00Z"
}
```

| Campo | Significado |
|---|---|
| `autor` | Identificador, usuario y avatar de quien publicó. `avatarUrl` es `null` sin avatar |
| `imagenUrl`, `imagenClave` | Imagen resultado, con URL firmada y clave estable (ver [api.md](api.md#2-formato-de-los-datos)) |
| `filtro` | Nombre del filtro aplicado |
| `texto` | Descripción de la publicación. Puede estar vacía |
| `meGusta`, `comentarios` | Totales de la publicación |
| `meGustaMio` | Si el usuario del token le dio me gusta |
| `privada` | Si solo la ve su autor |

Una publicación privada es visible solo para su autor. Para cualquier otro usuario, responde `404`, igual
que una inexistente.

### `POST /api/publicaciones`

Publica un procesamiento propio. Responde `201` con la publicación.

```json
{ "procesamientoId": "0a1b2c3d-5e6f-4a7b-8c9d-0e1f2a3b4c5d", "texto": "Atardecer en el campus", "privada": false }
```

| Campo | Obligatorio | Condición |
|---|---|---|
| `procesamientoId` | Sí | UUID de un procesamiento propio en estado `lista` |
| `texto` | No | Hasta 500 caracteres, sin espacios de los extremos. Si se omite, queda vacío |
| `privada` | No | `false` por defecto |

- Si la publicación es pública, se avisa a los demás usuarios conectados con el evento
  `publicacion_nueva` ([api-social.md](api-social.md)).
- Un procesamiento que no está en `lista` no se puede publicar, ni uno en curso ni uno fallido.

### `GET /api/publicaciones`

Inicio. Muestra las publicaciones públicas de todos los usuarios, de la más nueva a la más antigua.
Admite `limite` y `cursor`. Las privadas no aparecen aquí, ni siquiera para su autor: se consultan en
su perfil.

### `GET /api/usuarios/{id}/publicaciones`

Publicaciones de un usuario, de la más nueva a la más antigua, con `limite` y `cursor`. Las privadas
solo se incluyen si `id` es el usuario del token.

- Un usuario sin publicaciones devuelve una lista vacía.
- Un usuario que no existe, o un `id` que no es un UUID, responde `404 no_encontrado`.

### `GET /api/publicaciones/{id}`

Devuelve una publicación. Responde `404 no_encontrado` si no existe o si es privada y de otro usuario.

### `PATCH /api/publicaciones/{id}`

Cambia el texto y la privacidad. Solo el autor puede hacerlo:

```json
{ "texto": "Nuevo texto", "privada": true }
```

- Ambos campos son opcionales, pero hay que enviar al menos uno. Si no llega ninguno, responde
  `422 campo_invalido` sin `campo`.
- `texto` tiene las mismas condiciones que al publicar. Un texto vacío borra el anterior.
- Otros campos, como `imagenClave` o `filtro`, se ignoran: la imagen y el filtro no se pueden cambiar.
- Si la publicación pasa a privada, deja de aparecer en el Inicio y en el perfil de otros usuarios.
  Los eventos anteriores no se retiran.
- Responde `200` con la publicación actualizada.

### `DELETE /api/publicaciones/{id}`

Elimina la publicación, con sus comentarios y sus me gusta. Responde `204` sin cuerpo.

- La imagen del resultado se borra de Storage solo si el procesamiento de origen ya no existe. Si
  todavía existe, la imagen se conserva en su historial y el procesamiento puede volver a publicarse.
- Si Storage falla al borrar la imagen, la publicación ya está eliminada y la respuesta sigue siendo
  `204`. El archivo queda sin referencia y el fallo se registra en el servidor.
- No se emite ningún evento al eliminar.

## 4. Errores de perfiles y publicaciones

| HTTP | `codigo` | Ruta | Cuándo |
|---|---|---|---|
| 404 | `no_encontrado` | `GET /api/yo` | La cuenta no tiene perfil |
| 404 | `no_encontrado` | `GET /api/usuarios/{id}` y otras rutas con `{id}` | El perfil o la publicación no existe, es privada y ajena, o el `id` no es un UUID |
| 400 | `cuerpo_invalido` | `POST /api/publicaciones` | JSON mal formado o un campo con tipo equivocado |
| 404 | `no_encontrado` | `POST /api/publicaciones` | El procesamiento no existe o es de otro usuario |
| 409 | `procesamiento_no_listo` | `POST /api/publicaciones` | El procesamiento no está en `lista` |
| 409 | `ya_publicado` | `POST /api/publicaciones` | El procesamiento ya tiene una publicación |
| 403 | `prohibido` | `PATCH` y `DELETE /api/publicaciones/{id}` | La publicación es pública y de otro usuario. Una privada ajena responde 404 |
| 413 | `archivo_muy_grande` | `PUT /api/yo/avatar` | El avatar supera 2 MB |
| 415 | `formato_no_admitido` | `PUT /api/yo/avatar` | El contenido no es JPG, PNG ni WEBP, o la petición no es multipart |
| 422 | `campo_invalido` | Perfil, disponibilidad y publicaciones | Un campo no cumple lo exigido. `campo` indica cuál |
| 502 | `storage_no_disponible` | `PUT /api/yo/avatar` | Storage no aceptó la subida |
