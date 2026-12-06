# Referencia de la API

Base: `http://<host>:8080/api`. Todas las rutas de este documento cuelgan de ese prefijo.

## Convenciones

- **Autenticación.** Todas las rutas exigen la cabecera `Authorization: Bearer <token>` con el
  token que emite Supabase Auth, salvo `GET /salud` y `GET /usuarios/disponible`, que son
  públicas. El usuario es siempre el del token; ninguna ruta recibe un identificador de
  usuario para actuar en su nombre. Ver [seguridad.md](seguridad.md).
- **Formato.** Las peticiones y respuestas son JSON en UTF-8, con los campos en
  `camelCase`. Las imágenes se envían como `multipart/form-data`. Las fechas son ISO 8601 en
  UTC con precisión de segundos (`2026-11-29T15:04:05Z`).
- **Identificadores.** Son UUID. Un identificador de la ruta que no es un UUID responde
  `404 no_encontrado`.
- **Imágenes.** Las URL de originales y resultados están firmadas y tienen una hora de vigencia; la `...Clave`
  correspondiente es la ruta estable del archivo. La URL del avatar es pública.
- **Errores.** `application/problem+json` con un `codigo` estable. Ver [Errores](#errores).

### Paginación por cursor

Las listas aceptan dos parámetros de consulta y responden con la misma forma:

| Parámetro | Descripción |
|---|---|
| `limite` | Entero de 1 a 50. Si se omite, se usa el valor por defecto de la lista |
| `cursor` | Valor de `siguienteCursor` de la página anterior. Se omite para pedir la primera |

```json
{
  "elementos": [],
  "siguienteCursor": "MjAyNi0xMS0yOVQxNTowNDowNVp8...",
  "hayMas": true
}
```

`siguienteCursor` es `null` cuando `hayMas` es `false`. El cursor es un texto opaco. Un
`limite` o un `cursor` inválido responde `422 campo_invalido` con `campo` igual a `limite` o
`cursor`.

| Lista | Orden | Límite por defecto |
|---|---|---|
| `GET /publicaciones` (Inicio) | Más nueva primero | 10 |
| `GET /usuarios/{id}/publicaciones` | Más nueva primero | 18 |
| `GET /historial` | Más nuevo primero | 15 |
| `GET /historial/fotos` | Foto con el procesamiento más reciente primero | 10 |
| `GET /publicaciones/{id}/comentarios` | Más antiguo primero | 20 |
| `GET /usuarios/{id}/seguidores` y `GET /yo/seguidos` | Relación más reciente primero | 20 |

## Resumen de rutas

| Recurso | Método y ruta | Descripción |
|---|---|---|
| Salud | `GET /salud` | Estado del backend (pública) |
| Perfiles | `GET /usuarios/disponible` | Disponibilidad de un nombre de usuario (pública) |
| | `GET /yo` | Perfil propio |
| | `PATCH /yo` | Editar nombre y descripción |
| | `PUT /yo/avatar` | Cambiar el avatar |
| | `GET /usuarios/{id}` | Perfil de un usuario |
| Seguidores | `PUT /usuarios/{id}/seguir` | Seguir a un usuario |
| | `DELETE /usuarios/{id}/seguir` | Dejar de seguir |
| | `GET /usuarios/{id}/seguidores` | Seguidores propios |
| | `GET /yo/seguidos` | Usuarios que sigo |
| Filtros | `GET /filtros` | Catálogo de filtros y parámetros |
| Procesamientos | `POST /procesamientos` | Aplicar un filtro |
| | `GET /procesamientos/{id}` | Detalle de un procesamiento |
| | `GET /procesamientos/{id}/metricas` | Métricas de GPU |
| | `GET /procesamientos/{id}/foto` | Foto del procesamiento con todos sus procesamientos |
| | `DELETE /procesamientos/{id}` | Eliminar un procesamiento |
| Historial | `GET /historial` | Procesamientos propios |
| | `GET /historial/fotos` | Historial agrupado por foto |
| Publicaciones | `POST /publicaciones` | Publicar un procesamiento |
| | `GET /publicaciones` | Inicio |
| | `GET /usuarios/{id}/publicaciones` | Publicaciones de un usuario |
| | `GET /publicaciones/{id}` | Detalle de una publicación |
| | `PATCH /publicaciones/{id}` | Editar texto y privacidad |
| | `DELETE /publicaciones/{id}` | Eliminar una publicación |
| Me gusta | `PUT /publicaciones/{id}/me-gusta` | Dar me gusta |
| | `DELETE /publicaciones/{id}/me-gusta` | Quitar me gusta |
| Comentarios | `GET /publicaciones/{id}/comentarios` | Listar comentarios |
| | `POST /publicaciones/{id}/comentarios` | Comentar |
| | `DELETE /comentarios/{id}` | Eliminar un comentario |
| Eventos | `GET /eventos` | Flujo SSE de me gusta, comentarios y publicaciones nuevas |

## Salud

### `GET /salud`

Pública. Consulta a la vez la base de datos y el servicio de GPU.

```json
{ "estado": "ok", "baseDeDatos": "ok", "gpu": "ok" }
```

- `200`: la base de datos responde. Si el servicio de GPU no está disponible, `gpu` vale
  `no_disponible` y `estado` sigue en `ok`, porque las funciones sociales no dependen de la GPU.
- `503`: la base de datos no responde; `estado` y `baseDeDatos` valen `no_disponible`. Esta
  respuesta no es un `ProblemDetail`.

## Perfiles

Esquema `perfil`:

```json
{
  "id": "3f0c1d9e-6c1b-4a52-9d3a-0b7e5c2a8f10",
  "usuario": "paul",
  "nombre": "Paul Sebastián",
  "correo": "paul@ejemplo.com",
  "descripcion": "Fotografía y filtros",
  "avatarUrl": "https://<proyecto>.supabase.co/storage/v1/object/public/avatares/3f0c.../a1b2.webp",
  "publicaciones": 12,
  "meGusta": 87,
  "seguidores": 5,
  "loSigo": false
}
```

`correo` solo aparece en el perfil propio. `avatarUrl` es `null` si no tiene avatar. Los
contadores `publicaciones` y `meGusta` solo cuentan las publicaciones que quien consulta
puede ver: las públicas y, si el perfil es el propio, también las privadas. `loSigo` indica si
quien consulta sigue a ese usuario.

### `GET /usuarios/disponible`

Pública. Indica si un nombre de usuario está libre, sin distinguir mayúsculas. Se consulta
antes del registro.

| Parámetro | Descripción |
|---|---|
| `usuario` | Obligatorio. De 3 a 20 letras, números, punto o guion bajo |

```json
{ "usuario": "paul", "disponible": true }
```

Errores: `422 campo_invalido` (`campo`: `usuario`) si falta o no cumple el formato.

### `GET /yo`

Perfil propio, con `correo`. Errores: `404 no_encontrado` si el perfil no existe.

### `PATCH /yo`

Cambia el nombre y la descripción. Se envía al menos uno de los dos.

```json
{ "nombre": "Paul Sebastián", "descripcion": "Fotografía y filtros" }
```

| Campo | Regla |
|---|---|
| `nombre` | De 3 a 60 caracteres, después de recortar los espacios del inicio y del final |
| `descripcion` | Hasta 150 caracteres. Una cadena vacía la borra |

Respuesta `200`: el perfil propio actualizado.

Errores: `422 campo_invalido` con el `campo` correspondiente si un dato no cumple su regla, si
no se envía ninguno, o si se intenta cambiar `usuario` o `correo`, que no son editables;
`400 cuerpo_invalido` si el JSON está mal formado o un campo tiene un tipo equivocado.

### `PUT /yo/avatar`

Cambia el avatar. `multipart/form-data` con la parte `imagen`: un archivo JPEG, PNG o WEBP de
hasta 2 MB. El formato se determina por el contenido del archivo, no por su extensión ni por
el tipo que declara el cliente. El archivo anterior se elimina.

Respuesta `200`: el perfil propio con la nueva `avatarUrl`.

Errores: `400 cuerpo_invalido` (falta la parte `imagen` o no es un archivo),
`413 archivo_muy_grande`, `415 formato_no_admitido`, `502 storage_no_disponible`.

### `GET /usuarios/{id}`

Perfil de cualquier usuario, sin `correo`. Errores: `404 no_encontrado`.

## Seguidores

Las respuestas de seguir y dejar de seguir son el `perfil` del usuario afectado, con `loSigo`
y `seguidores` actualizados. Ambas operaciones son idempotentes.

### `PUT /usuarios/{id}/seguir`

Sigue al usuario `id`. Errores: `422 campo_invalido` (`campo`: `id`) si es el propio usuario;
`404 no_encontrado` si el usuario no existe.

### `DELETE /usuarios/{id}/seguir`

Deja de seguir al usuario `id`. Mismos errores que la ruta anterior.

### `GET /usuarios/{id}/seguidores`

Página de `perfil` con quienes siguen al usuario. Solo se puede consultar la lista propia:
`id` debe ser el del token. Errores: `403 prohibido` si es de otra cuenta; `404 no_encontrado`
si no es un UUID; `422 campo_invalido` por `limite` o `cursor`.

### `GET /yo/seguidos`

Página de `perfil` con los usuarios que sigue quien consulta. Errores: `422 campo_invalido` por
`limite` o `cursor`.

## Filtros

### `GET /filtros`

Catálogo de filtros y parámetros, igual para todos los usuarios. Un parámetro de tipo `opcion`
lleva `valores`; uno de tipo `numero` lleva `minimo` y `maximo`. `defecto` es el valor que se
aplica cuando se omite.

```json
[
  {
    "filtro": "media",
    "parametros": [
      { "nombre": "nivel", "tipo": "opcion", "valores": ["bajo", "medio", "fuerte"], "defecto": "medio" }
    ]
  },
  {
    "filtro": "nitidez",
    "parametros": [
      { "nombre": "intensidad", "tipo": "numero", "minimo": 0, "maximo": 2, "defecto": 1 }
    ]
  },
  { "filtro": "ups", "parametros": [] }
]
```

El catálogo completo es:

| Filtro | Parámetro | Tipo | Valores | Por defecto |
|---|---|---|---|---|
| `media` | `nivel` | `opcion` | `bajo`, `medio`, `fuerte` | `medio` |
| `nitidez` | `intensidad` | `numero` | 0 a 2 | 1 |
| `laplaciano` | `intensidad` | `numero` | 3 a 10 | 6 |
| `relieve` | `intensidad` | `numero` | 0 a 2 | 1 |
| `ups` | — | — | — | — |
| `cromatica` | `variante` | `opcion` | `horizontal`, `vertical`, `extremo` | `horizontal` |

## Procesamientos

Esquema `procesamiento`:

```json
{
  "id": "9b1c6a0e-2d34-4c77-8f6e-5a1d0c3b7e92",
  "filtro": "laplaciano",
  "parametros": { "intensidad": 6.0 },
  "estado": "lista",
  "originalUrl": "https://<proyecto>.supabase.co/storage/v1/object/sign/originales/3f0c.../9b1c.jpg?token=...",
  "originalClave": "originales/3f0c.../9b1c....jpg",
  "resultadoUrl": "https://<proyecto>.supabase.co/storage/v1/object/sign/resultados/3f0c.../9b1c....jpg?token=...",
  "resultadoClave": "resultados/3f0c.../9b1c....jpg",
  "creado": "2026-11-29T15:04:05Z",
  "publicacionId": null
}
```

- `estado`: `aplicando`, `lista` o `fallo`.
- `parametros`: los valores que aplicó el servicio, incluidos los valores por defecto.
- `resultadoUrl` y `resultadoClave` son `null` salvo en estado `lista`. `originalUrl` es `null`
  si el original no llegó a subirse.
- `publicacionId`: la publicación creada a partir del procesamiento, o `null`.
- `error`: solo aparece en estado `fallo`, con el código del error (por ejemplo `cola_llena`,
  `pixeles_excedidos`, `storage_no_disponible` o `solicitud_cancelada`).

### `POST /procesamientos`

Aplica un filtro. `multipart/form-data`:

| Parte | Obligatoria | Descripción |
|---|---|---|
| `imagen` | Una de las dos | Archivo JPEG, PNG o WEBP de hasta 25 MB |
| `originalDe` | Una de las dos | Identificador de un procesamiento propio en estado `lista`, cuyo original se reutiliza sin volver a enviar la imagen |
| `filtro` | Sí | Uno de los filtros de `GET /filtros` |
| `nivel`, `intensidad`, `direccion` | No | Parámetros del filtro. Los que el filtro no usa se ignoran; los omitidos toman su valor por defecto |

Se envía `imagen` o `originalDe`, no las dos. El formato de la imagen se determina por su
contenido.

Respuesta:

- `201`: el procesamiento creado, en estado `lista`.
- `200`: con `originalDe`, cuando ya existía un procesamiento terminado con el mismo filtro y
  los mismos parámetros sobre ese original; se devuelve ese y no se llama a la GPU.

Errores antes de registrar la solicitud. No llevan `procesamientoId`, salvo `procesamiento_en_curso`, que incluye el de la solicitud que sigue en curso:

| Estado | `codigo` | Causa |
|---|---|---|
| 400 | `cuerpo_invalido` | Falta `filtro`, no llega ni `imagen` ni `originalDe`, o llegan las dos |
| 404 | `no_encontrado` | `originalDe` no es un procesamiento propio en estado `lista` |
| 413 | `archivo_muy_grande` | La imagen supera 25 MB |
| 415 | `formato_no_admitido` | La imagen no es JPEG, PNG ni WEBP |
| 422 | `parametro_invalido` | El filtro no existe o un parámetro tiene una opción inexistente, un número fuera de rango o un tipo equivocado; `campo` indica cuál |
| 409 | `procesamiento_en_curso` | Con `originalDe`, la misma solicitud sigue en curso; su `procesamientoId` es el de la que está en curso |

Errores después de registrarla: el procesamiento queda en `fallo` y la respuesta incluye su
`procesamientoId`:

| Estado | `codigo` | Causa |
|---|---|---|
| 413 | `archivo_muy_grande`, `lado_excedido`, `pixeles_excedidos` | La imagen supera los límites del servicio de GPU |
| 415 | `formato_no_admitido`, `imagen_danada` | El servicio no puede leer la imagen |
| 422 | `imagen_muy_pequena`, `parametro_invalido` | La imagen es demasiado pequeña o el servicio rechazó el filtro o los parámetros |
| 429 | `cola_llena` | La cola del servicio de GPU está llena; puede reintentarse en unos segundos |
| 503 | `gpu_no_disponible` | El servicio no está disponible o no tiene memoria de GPU suficiente |
| 504 | `tiempo_agotado` | El servicio no respondió a tiempo |
| 502 | `error_procesamiento` | El servicio falló o devolvió una respuesta incompleta o ilegible |
| 502 | `storage_no_disponible` | Falló Supabase Storage |

Ejemplo de error con el procesamiento registrado:

```json
{
  "type": "about:blank",
  "title": "Too Many Requests",
  "status": 429,
  "detail": "El servicio de filtros está saturado; puede reintentarse en unos segundos",
  "instance": "/api/procesamientos",
  "codigo": "cola_llena",
  "procesamientoId": "9b1c6a0e-2d34-4c77-8f6e-5a1d0c3b7e92"
}
```

### `GET /procesamientos/{id}`

Un procesamiento propio, con el esquema `procesamiento`. Errores: `404 no_encontrado` si no
existe o es de otro usuario.

### `GET /procesamientos/{id}/metricas`

Métricas de GPU de un procesamiento propio.

```json
{
  "procesamientoId": "9b1c6a0e-2d34-4c77-8f6e-5a1d0c3b7e92",
  "gpuSolicitudId": "0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f",
  "filtro": "laplaciano",
  "estado": "lista",
  "ancho": 1920,
  "alto": 1280,
  "hilosLanzados": 4915200,
  "msKernel": 4.46,
  "msCpuGpu": 3.3,
  "msGpuCpu": 3.2,
  "msTotalServicio": 94.8,
  "msTotalApi": 231.5,
  "tiemposServicio": { "decodificacion": 46.3, "cola": 0.1, "gpu": 37.2, "codificacion": 11.0, "total": 94.8 },
  "kernels": [
    { "orden": 1, "kernel": "convolucion_gris", "bloque": [16, 16], "grid": [120, 80], "hilos": 2457600, "ms": 1.1 },
    { "orden": 2, "kernel": "convolucion_gris", "bloque": [16, 16], "grid": [120, 80], "hilos": 2457600, "ms": 3.36 }
  ]
}
```

- `hilosLanzados` y `msKernel` son la suma de todos los kernels. `msTotalApi` es el tiempo de
  punta a punta en el backend; `msTotalServicio`, el del servicio de GPU.
- `bloque` y `grid` tienen dos valores y `hilos` es su producto. `kernels` está en el orden en
  que se lanzaron.
- Si el procesamiento falló antes de lanzar kernels, no hay métricas: los campos numéricos y
  `tiemposServicio` son `null` y `kernels` está vacío. `gpuSolicitudId` puede existir aun así,
  si el servicio respondió con un error.

Errores: `404 no_encontrado`.

### `GET /procesamientos/{id}/foto`

La foto de un procesamiento propio, con todos sus procesamientos y la ficha técnica de GPU de
cada uno. Respuesta: esquema `foto` (ver [`GET /historial/fotos`](#get-historialfotos)), donde cada
procesamiento incluye además `metricas` con los mismos campos que `GET /procesamientos/{id}/metricas`,
salvo `procesamientoId`, `filtro` y `estado`.

Errores: `404 no_encontrado`.

### `DELETE /procesamientos/{id}`

Elimina un procesamiento propio y sus archivos: el original, salvo que otro procesamiento de
la misma foto lo siga usando, y el resultado, salvo que el procesamiento esté publicado (en
ese caso se conserva porque es la imagen de la publicación). Respuesta `204`.

Errores: `404 no_encontrado`; `409 procesamiento_en_curso` si está en estado `aplicando`.
Si Storage falla después de eliminar la fila, la respuesta sigue siendo `204`.

## Historial

### `GET /historial`

Página de `procesamiento` propios, del más nuevo al más antiguo, en cualquier estado. Admite
`limite` y `cursor`.

### `GET /historial/fotos`

Página del historial agrupado por foto. Cada foto reúne todos sus procesamientos, y una foto
nunca se reparte entre dos páginas. Admite `limite` y `cursor`.

Esquema `foto`:

```json
{
  "originalClave": "originales/3f0c.../9b1c....jpg",
  "originalUrl": "https://<proyecto>.supabase.co/storage/v1/object/sign/originales/...?token=...",
  "creado": "2026-11-29T15:04:05Z",
  "procesamientos": [
    {
      "id": "9b1c6a0e-2d34-4c77-8f6e-5a1d0c3b7e92",
      "filtro": "cromatica",
      "parametros": { "variante": "horizontal" },
      "estado": "lista",
      "resultadoUrl": "https://<proyecto>.supabase.co/storage/v1/object/sign/resultados/...?token=...",
      "resultadoClave": "resultados/3f0c.../9b1c....jpg",
      "publicacionId": null,
      "creado": "2026-11-29T15:04:05Z"
    }
  ]
}
```

- `originalClave` identifica a la foto. `creado` es el instante del procesamiento más
  reciente. `procesamientos` va del más nuevo al más antiguo y nunca está vacía.
- Cada procesamiento no repite el original. En estado `fallo` incluye `error`.
- `originalUrl` puede ser `null` en una foto sin ningún procesamiento terminado, porque su
  original pudo no subirse.

## Publicaciones

Esquema `publicacion`:

```json
{
  "id": "c2a7e3f4-1b8d-4e90-a6c5-7d4f9b0e1a23",
  "autor": {
    "id": "3f0c1d9e-6c1b-4a52-9d3a-0b7e5c2a8f10",
    "usuario": "paul",
    "avatarUrl": null
  },
  "imagenUrl": "https://<proyecto>.supabase.co/storage/v1/object/sign/resultados/...?token=...",
  "imagenClave": "resultados/3f0c.../9b1c....jpg",
  "filtro": "cromatica",
  "texto": "Bordes del edificio",
  "meGusta": 3,
  "meGustaMio": true,
  "comentarios": 2,
  "privada": false,
  "creada": "2026-11-29T15:04:05Z"
}
```

Una publicación privada solo la ve su autor. Para cualquier otro usuario es indistinguible
de una inexistente y responde `404 no_encontrado`.

### `POST /publicaciones`

Publica un procesamiento propio. La imagen de la publicación es el resultado del
procesamiento; no se copia.

```json
{ "procesamientoId": "9b1c6a0e-2d34-4c77-8f6e-5a1d0c3b7e92", "texto": "Bordes del edificio", "privada": false }
```

| Campo | Regla |
|---|---|
| `procesamientoId` | Obligatorio. UUID de un procesamiento propio |
| `texto` | Opcional. Hasta 500 caracteres; por defecto, vacío |
| `privada` | Opcional. Por defecto, `false` |

Respuesta `201`: la `publicacion` creada.

Errores: `422 campo_invalido` (`campo`: `procesamientoId` o `texto`); `404 no_encontrado` si el
procesamiento no existe o es ajeno; `409 procesamiento_no_listo` si no está en estado `lista`;
`409 ya_publicado` si ya tiene una publicación; `400 cuerpo_invalido` si el JSON es inválido.

### `GET /publicaciones`

Inicio: página de `publicacion` públicas de todos los usuarios. Las privadas no aparecen,
ni siquiera para su autor. Admite `limite` y `cursor`.

### `GET /usuarios/{id}/publicaciones`

Página de las publicaciones del usuario `id`. Las privadas solo se incluyen cuando `id` es el
usuario del token. Admite `limite` y `cursor`. Errores: `404 no_encontrado` si el usuario no
existe.

### `GET /publicaciones/{id}`

Una publicación. Errores: `404 no_encontrado` si no existe o es privada y ajena.

### `PATCH /publicaciones/{id}`

Cambia el texto y la privacidad de una publicación propia. Se envía al menos uno de los dos.

```json
{ "texto": "Nuevo texto", "privada": true }
```

Respuesta `200`: la `publicacion` actualizada.

Errores: `422 campo_invalido` si no se envía ningún campo o el texto supera 500 caracteres;
`403 prohibido` si la publicación es pública y de otro usuario; `404 no_encontrado` si no existe
o es privada y ajena.

### `DELETE /publicaciones/{id}`

Elimina una publicación propia con sus comentarios y me gusta. Respuesta `204`. El archivo de
la imagen se elimina solo si el procesamiento de origen ya no existe; si existe, se conserva en
el historial. Errores: `403 prohibido` y `404 no_encontrado`, como en `PATCH`.

## Me gusta

Ambas operaciones son idempotentes y responden `200`:

```json
{ "publicacionId": "c2a7e3f4-1b8d-4e90-a6c5-7d4f9b0e1a23", "meGusta": 4, "meGustaMio": true }
```

### `PUT /publicaciones/{id}/me-gusta`

Da el me gusta del usuario a una publicación visible. `meGusta` es el total tras la operación.

### `DELETE /publicaciones/{id}/me-gusta`

Quita el me gusta. La respuesta lleva `meGustaMio` en `false`.

Errores de ambas: `404 no_encontrado` si la publicación no existe o no es visible.

## Comentarios

Esquema `comentario`:

```json
{
  "id": "5e8b2c71-9a4d-4f06-b3e1-2c7a6d0f9b44",
  "autor": { "id": "3f0c1d9e-6c1b-4a52-9d3a-0b7e5c2a8f10", "usuario": "paul", "avatarUrl": null },
  "texto": "Muy buen resultado",
  "creado": "2026-11-29T15:10:00Z"
}
```

### `GET /publicaciones/{id}/comentarios`

Página de `comentario`, del más antiguo al más nuevo. Admite `limite` y `cursor`. Errores:
`404 no_encontrado` si la publicación no existe o no es visible.

### `POST /publicaciones/{id}/comentarios`

Agrega un comentario del usuario del token a una publicación visible.

```json
{ "texto": "Muy buen resultado" }
```

El texto se recorta y debe tener entre 1 y 300 caracteres. Respuesta `201`: el `comentario`.
Errores: `422 campo_invalido` (`campo`: `texto`) si falta, queda vacío o es demasiado largo;
`404 no_encontrado` si la publicación no existe o no es visible.

### `DELETE /comentarios/{id}`

Elimina un comentario. Pueden hacerlo su autor y el autor de la publicación. Respuesta `204`.
Errores: `403 prohibido` si el comentario es visible pero de otro usuario;
`404 no_encontrado` si no existe o su publicación no es visible.

## Eventos

### `GET /eventos`

Abre una conexión SSE (`text/event-stream`) que entrega los cambios de me gusta y comentarios
y las publicaciones públicas nuevas a medida que ocurren. Requiere el token en la cabecera `Authorization`. La conexión se
mantiene abierta hasta que el cliente la cierra. Los eventos de una publicación privada solo
llegan a su autor.

```
:conectado

event: me_gusta
data: {"publicacionId":"c2a7e3f4-1b8d-4e90-a6c5-7d4f9b0e1a23","meGusta":4}

event: comentario_nuevo
data: {"publicacionId":"c2a7e3f4-...","comentarios":3,"comentario":{"id":"5e8b2c71-...","autor":{"id":"3f0c1d9e-...","usuario":"paul","avatarUrl":null},"texto":"Muy buen resultado","creado":"2026-11-29T15:10:00Z"}}

event: comentario_eliminado
data: {"publicacionId":"c2a7e3f4-...","comentarios":2,"comentarioId":"5e8b2c71-..."}

event: publicacion_nueva
data: {"publicacionId":"9d41f6a2-...","autorId":"3f0c1d9e-..."}

:mantenimiento
```

| Evento | Datos |
|---|---|
| `me_gusta` | `publicacionId`, `meGusta`: total de me gusta. No incluye `meGustaMio`, que depende de quien lo recibe |
| `comentario_nuevo` | `publicacionId`, `comentarios`: total tras agregarlo, `comentario`: esquema `comentario` |
| `comentario_eliminado` | `publicacionId`, `comentarios`: total tras eliminarlo, `comentarioId` |
| `publicacion_nueva` | `publicacionId`, `autorId`. La aplicación consulta la publicación con `GET /publicaciones/{id}` cuando la necesita |

`publicacion_nueva` se emite al crear una publicación pública con `POST /publicaciones`. No se emite
para una publicación privada ni al editar o eliminar una publicación, y no se entrega a su propio
autor, que ya la recibe en la respuesta de la creación.

Los comentarios `:conectado` (al abrir) y `:mantenimiento` (cada 25 segundos) mantienen viva
la conexión y no son eventos. No hay reenvío de eventos perdidos: tras reconectar, el cliente
vuelve a consultar los datos que muestra.

## Errores

Las fallas se responden con `Content-Type: application/problem+json` (RFC 9457), salvo el `503` de `GET /salud`:

| Campo | Descripción |
|---|---|
| `type` | Siempre `about:blank` |
| `title` | Texto estándar del estado HTTP |
| `status` | Estado HTTP |
| `detail` | Descripción para quien desarrolla; no depende de ella la lógica de la app |
| `instance` | Ruta de la petición |
| `codigo` | Código estable con el que la app decide la alerta |
| `campo` | Dato de la petición al que se refiere el error, si corresponde |
| `procesamientoId` | Solo en `POST /procesamientos`: en las fallas posteriores al registro y en el `409 procesamiento_en_curso` |

Las respuestas de error nunca incluyen trazas de pila ni datos internos.

| Estado | `codigo` | Cuándo |
|---|---|---|
| 400 | `cuerpo_invalido` | JSON mal formado, campo con tipo equivocado, parte `multipart` ausente o inválida |
| 401 | `no_autenticado` | Falta el token, está vencido o no es válido |
| 403 | `prohibido` | El recurso es visible, pero la operación solo le corresponde a otro usuario |
| 404 | `no_encontrado` | El recurso no existe, no es un UUID o es privado y ajeno |
| 405 | `metodo_no_permitido` | El método no está permitido en la ruta |
| 406 | `no_aceptable` | No se puede responder en el formato pedido |
| 409 | `procesamiento_en_curso` | Se elimina un procesamiento en curso o se repite una solicitud que sigue en curso |
| 409 | `procesamiento_no_listo` | Se publica un procesamiento que no está en estado `lista` |
| 409 | `ya_publicado` | El procesamiento ya tiene una publicación |
| 413 | `archivo_muy_grande` | El archivo supera el límite de la ruta o del servicio de GPU |
| 413 | `lado_excedido`, `pixeles_excedidos` | La imagen supera las dimensiones que admite el servicio de GPU |
| 415 | `formato_no_admitido` | La imagen no es JPEG, PNG ni WEBP |
| 415 | `imagen_danada` | La imagen está incompleta o no se puede leer |
| 422 | `campo_invalido` | Un dato no cumple su regla; `campo` indica cuál |
| 422 | `parametro_invalido` | Filtro o parámetro de filtro inválido |
| 422 | `imagen_muy_pequena` | La imagen es demasiado pequeña para el servicio de GPU |
| 429 | `cola_llena` | La cola del servicio de GPU está llena |
| 500 | `error_interno` | Falla inesperada |
| 502 | `storage_no_disponible` | Falló Supabase Storage |
| 502 | `error_procesamiento` | El servicio de GPU falló o devolvió una respuesta inválida |
| 503 | `gpu_no_disponible` | El servicio de GPU no está disponible o no tiene memoria suficiente |
| 504 | `tiempo_agotado` | El servicio de GPU no respondió a tiempo |
| 4xx | `solicitud_invalida` | Otro error de la petición no previsto en la tabla |

El código `solicitud_cancelada` no se responde nunca: queda en el campo `error` de un
procesamiento cuando la app cerró la conexión antes de que terminara.
