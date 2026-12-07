# API de procesamientos e historial

Rutas para aplicar filtros a una foto, consultar el historial, ver las métricas de GPU y eliminar un
procesamiento. Lo común a toda la API está en [api.md](api.md). Las rutas se escriben sin la base `/api`.

Un **procesamiento** es la aplicación de un filtro a una foto. Cada solicitud crea uno, y el historial
guarda todos, también los que fallaron. Los filtros y sus parámetros se describen en
[servicio-gpu/filtros.md](servicio-gpu/filtros.md).

## 1. Catálogo de filtros

### `GET /api/filtros`

Devuelve los filtros disponibles y sus parámetros. El catálogo es el mismo para todos los usuarios y
no tiene parámetros de consulta. Responde `200` con una lista:

```json
[
  { "filtro": "media", "parametros": [
      { "nombre": "nivel", "tipo": "opcion", "valores": ["bajo", "medio", "fuerte"], "defecto": "medio" } ] },
  { "filtro": "nitidez", "parametros": [
      { "nombre": "intensidad", "tipo": "numero", "minimo": 0, "maximo": 2, "defecto": 1 } ] }
]
```

| Filtro | Parámetro | Tipo | Valores admitidos | Por defecto |
|---|---|---|---|---|
| `media` | `nivel` | opción | `bajo`, `medio`, `fuerte` | `medio` |
| `nitidez` | `intensidad` | número | de 0 a 2 | `1` |
| `laplaciano` | `intensidad` | número | de 3 a 10 | `6` |
| `relieve` | `intensidad` | número | de 0 a 2 | `1` |
| `ups` | ninguno | | | |
| `cromatica` | `variante` | opción | `horizontal`, `vertical`, `extremo` | `horizontal` |

- Un parámetro de tipo `opcion` trae `valores`. Uno de tipo `numero` trae `minimo` y `maximo`. Los
  campos que no corresponden al tipo no aparecen.
- Los números aceptan decimales. `1.50` se trata igual que `1.5`.

## 2. Esquema de un procesamiento

Las rutas de creación, historial y detalle devuelven este mismo objeto:

```json
{
  "id": "0a1b2c3d-5e6f-4a7b-8c9d-0e1f2a3b4c5d",
  "filtro": "media",
  "parametros": { "nivel": "fuerte" },
  "estado": "lista",
  "originalUrl": "https://<proyecto>.supabase.co/storage/v1/object/sign/originales/...",
  "originalClave": "originales/7c9e6679-7425-40de-944b-e07fc1f90ae7/0a1b2c3d-5e6f-4a7b-8c9d-0e1f2a3b4c5d.jpg",
  "resultadoUrl": "https://<proyecto>.supabase.co/storage/v1/object/sign/resultados/...",
  "resultadoClave": "resultados/7c9e6679-7425-40de-944b-e07fc1f90ae7/0a1b2c3d-5e6f-4a7b-8c9d-0e1f2a3b4c5d.jpg",
  "creado": "2026-12-06T15:04:05Z",
  "publicacionId": null
}
```

| Campo | Significado |
|---|---|
| `id` | Identificador del procesamiento |
| `filtro`, `parametros` | Filtro aplicado y sus valores. En `lista`, `parametros` incluye los que se omitieron con su valor por defecto; un filtro sin parámetros, como `ups`, devuelve `{}`. En `fallo`, solo aparecen los que se enviaron |
| `estado` | `aplicando` (en curso), `lista` (terminó bien) o `fallo` |
| `originalUrl`, `originalClave` | Original de la foto. La clave identifica a la foto: todos sus procesamientos la comparten. `originalUrl` es `null` si el original no llegó a subirse |
| `resultadoUrl`, `resultadoClave` | Imagen resultante. Solo tienen valor en `lista`; en los demás estados son `null` |
| `creado` | Instante de creación |
| `publicacionId` | Publicación creada a partir de este procesamiento, o `null` si no está publicado. Ver [api-perfiles.md](api-perfiles.md) |
| `error` | Solo en `fallo`. Código del error, descrito abajo. En los demás estados no aparece |

Valores posibles de `error`: el código que informó el servicio de GPU, por ejemplo `cola_llena`,
`imagen_muy_pequena` o `error_cuda`. Si el servicio no llegó a responder, o el fallo ocurrió en el
backend, el valor es uno de `gpu_no_disponible`, `tiempo_agotado`, `storage_no_disponible`,
`error_procesamiento`, `error_interno` o `solicitud_cancelada`.

## 3. Aplicar un filtro

### `POST /api/procesamientos`

Aplica un filtro a una foto. La petición es `multipart/form-data`, y la respuesta llega cuando el
procesamiento termina, con éxito o con error.

| Parte | Tipo | Obligatoria | Descripción |
|---|---|---|---|
| `imagen` | archivo | Una de estas dos | JPG, PNG o WEBP, de hasta 25 MB. Para una foto nueva |
| `originalDe` | texto (UUID) | Una de estas dos | Id de un procesamiento propio en `lista` cuyo original se reutiliza. Para aplicar otro filtro a una foto ya subida |
| `filtro` | texto | Sí | Nombre del filtro del catálogo |
| `nivel`, `intensidad`, `variante` | texto | No | Parámetros del filtro. Los que el filtro no usa se ignoran |

Las partes pueden llegar en cualquier orden. Cada solicitud lleva `imagen` o `originalDe`, nunca las dos.

### 3.1 Foto nueva

```
curl -X POST "http://<servidor>:8080/api/procesamientos" \
  -H "Authorization: Bearer <token>" \
  -F "imagen=@foto.jpg" \
  -F "filtro=media" \
  -F "nivel=fuerte"
```

```mermaid
sequenceDiagram
    participant App as App móvil
    participant API as Backend
    participant BD as Base de datos
    participant ST as Storage
    participant GPU as Servicio de GPU
    App->>API: POST /api/procesamientos
    API->>BD: Registra el procesamiento como aplicando
    API->>ST: Sube el original
    API->>GPU: Aplica el filtro
    API->>GPU: Descarga el resultado
    API->>ST: Guarda el resultado
    API->>BD: Marca lista y guarda las métricas
    API-->>App: 201 con el procesamiento
```

El backend valida la petición antes de registrar nada. Si la validación falla, no queda ningún rastro en
el historial. Cuando la validación pasa, el procesamiento queda registrado y, si algo falla después, se
marca como `fallo`.

Respuesta `201` con el procesamiento en `lista`:

```json
{
  "id": "0a1b2c3d-5e6f-4a7b-8c9d-0e1f2a3b4c5d",
  "filtro": "media",
  "parametros": { "nivel": "fuerte" },
  "estado": "lista",
  "originalUrl": "https://<proyecto>.supabase.co/storage/v1/object/sign/originales/...",
  "originalClave": "originales/7c9e6679-7425-40de-944b-e07fc1f90ae7/0a1b2c3d-5e6f-4a7b-8c9d-0e1f2a3b4c5d.jpg",
  "resultadoUrl": "https://<proyecto>.supabase.co/storage/v1/object/sign/resultados/...",
  "resultadoClave": "resultados/7c9e6679-7425-40de-944b-e07fc1f90ae7/0a1b2c3d-5e6f-4a7b-8c9d-0e1f2a3b4c5d.jpg",
  "creado": "2026-12-06T15:04:05Z",
  "publicacionId": null
}
```

Si el original es JPG, la clave termina en `jpg`; si es PNG o WEBP, termina en `png` o `webp`. El
resultado siempre es `jpg`.

### 3.2 Aplicar otro filtro a una foto ya subida

En lugar de `imagen`, se envía `originalDe` con el id de cualquier procesamiento propio en `lista` de
esa foto. El backend descarga el original de Storage y no vuelve a recibir la imagen:

```
curl -X POST "http://<servidor>:8080/api/procesamientos" \
  -H "Authorization: Bearer <token>" \
  -F "originalDe=0a1b2c3d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" \
  -F "filtro=nitidez" \
  -F "intensidad=1.5"
```

Antes de buscar el original, se validan el filtro y sus parámetros. Después, según el caso:

| Situación | Respuesta |
|---|---|
| `originalDe` no es un UUID, no existe, es de otro usuario o no está en `lista` | `404 no_encontrado`. No se registra nada |
| Ya existe un procesamiento propio en `lista` con el mismo original, filtro y parámetros | `200` con ese procesamiento. No se llama a la GPU y no se crea nada |
| Ya hay una solicitud idéntica en `aplicando` | `409 procesamiento_en_curso`, con el `procesamientoId` de la solicitud que sigue en curso |
| Cualquier otro caso | `201` con el procesamiento nuevo, sin subir el original otra vez |

Cómo se decide si una solicitud es idéntica:

- Se comparan los parámetros que el filtro usa. Un parámetro omitido equivale a su valor por defecto:
  omitir `nivel` es lo mismo que enviar `medio`.
- Un procesamiento en `fallo` nunca se devuelve como repetido: se vuelve a procesar.
- Una fila en `aplicando` durante más de 5 minutos se considera abandonada y no bloquea una solicitud nueva.

### 3.3 Fallos y cancelaciones

Cuando la solicitud se registró y después falla algo (la GPU, Storage, la base de datos o un error
interno), el procesamiento queda en `fallo` y la respuesta es el error correspondiente con el
`procesamientoId`. Así la aplicación puede localizar el intento en el historial:

```json
{
  "type": "about:blank",
  "title": "Service Unavailable",
  "status": 503,
  "detail": "El servicio de filtros no puede procesar la imagen en este momento",
  "instance": "/api/procesamientos",
  "codigo": "gpu_no_disponible",
  "procesamientoId": "0a1b2c3d-5e6f-4a7b-8c9d-0e1f2a3b4c5d"
}
```

- En un fallo, el original ya subido se conserva porque forma parte del intento. Si el resultado llegó a
  guardarse, se elimina.
- Si la aplicación cierra la conexión antes de que termine, el procesamiento queda en `fallo` con
  `error` igual a `solicitud_cancelada`. La excepción es que el resultado ya se estuviera guardando en
  la base de datos: en ese caso termina en `lista`. Nunca queda en `aplicando`.
- Si el servicio de GPU está detenido, la respuesta tarda lo que tarda la conexión en fallar, unos
  5 segundos, más la subida del original. Después responde `503 gpu_no_disponible`.

## 4. Historial

### `GET /api/historial`

Procesamientos del usuario, de más nuevo a más antiguo, con `limite` y `cursor`. Incluye los de cualquier
estado, también los fallidos. Cada elemento tiene el esquema de la sección 2.

Un procesamiento fallido se ve así en la lista:

```json
{
  "id": "5b1d2e7a-3c4f-4e8a-9b7d-2f6a1c0e9d11",
  "filtro": "nitidez",
  "parametros": { "intensidad": 1.5 },
  "estado": "fallo",
  "originalUrl": "https://<proyecto>.supabase.co/storage/v1/object/sign/originales/...",
  "originalClave": "originales/7c9e6679-7425-40de-944b-e07fc1f90ae7/0a1b2c3d-5e6f-4a7b-8c9d-0e1f2a3b4c5d.jpg",
  "resultadoUrl": null,
  "resultadoClave": null,
  "creado": "2026-12-06T15:10:00Z",
  "publicacionId": null,
  "error": "imagen_muy_pequena"
}
```

### `GET /api/historial/fotos`

El mismo historial, agrupado por foto. Cada elemento es una foto con todos sus procesamientos. Admite
`limite` y `cursor`, y el límite cuenta fotos.

| Campo de la foto | Significado |
|---|---|
| `originalClave` | Identifica la foto |
| `originalUrl` | URL firmada del original, o `null` si no llegó a subirse |
| `creado` | Fecha del procesamiento más reciente de la foto |
| `procesamientos` | Todos los procesamientos de la foto, del más nuevo al más antiguo. Nunca está vacía |

Cada procesamiento de la lista tiene los campos de la sección 2 sin `originalUrl` ni `originalClave`,
que son los de la foto:

```json
{
  "elementos": [
    {
      "originalClave": "originales/7c9e6679-7425-40de-944b-e07fc1f90ae7/0a1b2c3d-5e6f-4a7b-8c9d-0e1f2a3b4c5d.jpg",
      "originalUrl": "https://<proyecto>.supabase.co/storage/v1/object/sign/originales/...",
      "creado": "2026-12-06T15:10:00Z",
      "procesamientos": [
        {
          "id": "5b1d2e7a-3c4f-4e8a-9b7d-2f6a1c0e9d11",
          "filtro": "nitidez",
          "parametros": { "intensidad": 1.5 },
          "estado": "lista",
          "resultadoUrl": "https://<proyecto>.supabase.co/storage/v1/object/sign/resultados/...",
          "resultadoClave": "resultados/7c9e6679-7425-40de-944b-e07fc1f90ae7/5b1d2e7a-3c4f-4e8a-9b7d-2f6a1c0e9d11.jpg",
          "publicacionId": null,
          "creado": "2026-12-06T15:10:00Z"
        }
      ]
    }
  ],
  "siguienteCursor": null,
  "hayMas": false
}
```

Las fotos van de la más reciente a la más antigua según su procesamiento más reciente. Una foto a la que
se aplica un filtro nuevo sube al principio de la lista.

### `GET /api/procesamientos/{id}`

Un procesamiento del usuario, con el esquema de la sección 2. Responde `404 no_encontrado` si no existe,
es de otro usuario o `id` no es un UUID.

### `GET /api/procesamientos/{id}/foto`

La foto a la que pertenece el procesamiento, con todos sus procesamientos. A diferencia de la lista, cada
procesamiento incluye `metricas`, su ficha técnica de GPU. El `id` puede ser el de cualquier procesamiento
de la foto, en cualquier estado.

```json
{
  "originalClave": "originales/7c9e6679-7425-40de-944b-e07fc1f90ae7/0a1b2c3d-5e6f-4a7b-8c9d-0e1f2a3b4c5d.jpg",
  "originalUrl": "https://<proyecto>.supabase.co/storage/v1/object/sign/originales/...",
  "creado": "2026-12-06T15:04:05Z",
  "procesamientos": [
    {
      "id": "0a1b2c3d-5e6f-4a7b-8c9d-0e1f2a3b4c5d",
      "filtro": "laplaciano",
      "parametros": { "intensidad": 6 },
      "estado": "lista",
      "resultadoUrl": "https://<proyecto>.supabase.co/storage/v1/object/sign/resultados/...",
      "resultadoClave": "resultados/7c9e6679-7425-40de-944b-e07fc1f90ae7/0a1b2c3d-5e6f-4a7b-8c9d-0e1f2a3b4c5d.jpg",
      "publicacionId": null,
      "creado": "2026-12-06T15:04:05Z",
      "metricas": {
        "gpuSolicitudId": "0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f",
        "ancho": 1920,
        "alto": 1280,
        "hilosLanzados": 2457600,
        "msKernel": 1.1,
        "msCpuGpu": 3.3,
        "msGpuCpu": 3.2,
        "msTotalServicio": 94.8,
        "msTotalApi": 410.2,
        "tiemposServicio": { "decodificacion": 46.3, "cola": 0.1, "gpu": 37.2, "codificacion": 11.0, "total": 94.8 },
        "kernels": [
          { "orden": 1, "kernel": "convolucion_gris", "bloque": [16, 16], "grid": [120, 80], "hilos": 2457600, "ms": 1.1 }
        ]
      }
    }
  ]
}
```

Un procesamiento sin métricas, porque falló antes de lanzar kernels o porque sigue en `aplicando`, trae
`metricas` con los campos numéricos y `tiemposServicio` en `null`, y `kernels` vacío. No se inventan
valores. `gpuSolicitudId` puede tener valor aunque no haya kernels, si el servicio de GPU respondió con
error.

### `GET /api/procesamientos/{id}/metricas`

Las métricas de GPU de un procesamiento. Sirven para ver cuánto tardó cada parte del cálculo y para
cruzarlo con los registros del servicio de GPU.

```json
{
  "procesamientoId": "0a1b2c3d-5e6f-4a7b-8c9d-0e1f2a3b4c5d",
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
  "msTotalApi": 410.2,
  "tiemposServicio": { "decodificacion": 46.3, "cola": 0.1, "gpu": 37.2, "codificacion": 11.0, "total": 94.8 },
  "kernels": [
    { "orden": 1, "kernel": "convolucion_gris", "bloque": [16, 16], "grid": [120, 80], "hilos": 2457600, "ms": 1.1 },
    { "orden": 2, "kernel": "convolucion_gris", "bloque": [16, 16], "grid": [120, 80], "hilos": 2457600, "ms": 3.36 }
  ]
}
```

| Campo | Significado |
|---|---|
| `gpuSolicitudId` | Identificador que el servicio de GPU asignó a la solicitud. `null` si el servicio no llegó a responder |
| `ancho`, `alto` | Tamaño de la imagen en píxeles |
| `hilosLanzados` | Suma de los hilos de todos los kernels |
| `msKernel` | Tiempo de ejecución de los kernels en la GPU |
| `msCpuGpu` | Copia de la imagen del host al dispositivo (Host a Device) |
| `msGpuCpu` | Copia del resultado del dispositivo al host (Device a Host) |
| `msTotalServicio` | Tiempo total dentro del servicio de GPU |
| `msTotalApi` | Tiempo de punta a punta en el backend, desde que llega la petición |
| `tiemposServicio` | Desglose del servicio: `decodificacion`, `cola`, `gpu`, `codificacion` y `total` |
| `kernels` | Lanzamientos en orden. `bloque` y `grid` tienen dos valores, y `hilos` es el producto de los cuatro |

Los campos de `metricas` en `GET /api/procesamientos/{id}/foto` son los mismos que aquí, sin
`procesamientoId`, `filtro` ni `estado`, que ya vienen en el procesamiento. Si el procesamiento no tiene
métricas, se aplica el mismo criterio de `null` y lista vacía que en `GET /api/procesamientos/{id}/foto`.

## 5. Eliminar un procesamiento

### `DELETE /api/procesamientos/{id}`

Elimina el procesamiento, con sus métricas, y los archivos que ya no hacen falta. Responde `204` sin
cuerpo.

- Se borra el resultado, salvo que el procesamiento esté publicado: entonces la imagen es la de la
  publicación y se conserva.
- Se borra el original solo si ningún otro procesamiento de la foto lo usa. El último procesamiento de la
  foto es el que elimina el original.
- Un procesamiento en `aplicando` no se puede eliminar todavía. Responde `409 procesamiento_en_curso` y
  no cambia nada. Se puede eliminar cuando termine.
- Si Storage falla al borrar los archivos, el procesamiento ya no existe y la respuesta sigue siendo `204`.
  Los archivos quedan sin referencia y el fallo se registra en el servidor.
- Las URL firmadas emitidas antes de borrar dejan de funcionar. La red de distribución de Supabase puede
  seguir sirviendo unos minutos una copia en caché.

## 6. Errores de procesamientos e historial

| HTTP | `codigo` | Ruta | Cuándo |
|---|---|---|---|
| 400 | `cuerpo_invalido` | `POST /api/procesamientos` | Falta `filtro`; falta `imagen` y `originalDe`, o llegan las dos; `originalDe` está vacío; `imagen` es un campo de texto |
| 404 | `no_encontrado` | `POST` con `originalDe` | El procesamiento de origen no existe, es de otro usuario o no está en `lista`. No se registra nada |
| 404 | `no_encontrado` | `GET` y `DELETE /api/procesamientos/{id}`, `GET .../foto` y `GET .../metricas` | No existe, es de otro usuario o `id` no es un UUID |
| 409 | `procesamiento_en_curso` | `POST` con `originalDe` | Ya hay una solicitud idéntica en curso. Incluye `procesamientoId` |
| 409 | `procesamiento_en_curso` | `DELETE /api/procesamientos/{id}` | El procesamiento sigue en `aplicando` |
| 413 | `archivo_muy_grande` | `POST /api/procesamientos` | La imagen supera 25 MB |
| 413 | `lado_excedido`, `pixeles_excedidos` | `POST /api/procesamientos` | La GPU rechaza la imagen por su tamaño |
| 415 | `formato_no_admitido` | `POST /api/procesamientos` | El contenido no es JPG, PNG ni WEBP, o la petición no es `multipart/form-data` |
| 415 | `imagen_danada` | `POST /api/procesamientos` | La GPU no puede leer los píxeles de la imagen |
| 422 | `parametro_invalido` | `POST /api/procesamientos` | El filtro no existe, una opción no está en su lista, un número está fuera de rango o no es un número. `campo` indica el filtro o el parámetro |
| 422 | `imagen_muy_pequena` | `POST /api/procesamientos` | La GPU rechaza la imagen por ser demasiado pequeña para el filtro |
| 422 | `campo_invalido` | `GET /api/historial` y `GET /api/historial/fotos` | `limite` o `cursor` no válidos |
| 429 | `cola_llena` | `POST /api/procesamientos` | La GPU está saturada. Se puede reintentar tras unos segundos |
| 502 | `error_procesamiento` | `POST /api/procesamientos` | La GPU devolvió un error de cálculo, o una respuesta incompleta |
| 502 | `storage_no_disponible` | `POST /api/procesamientos` | Storage rechazó o no respondió la operación. Incluye `procesamientoId` |
| 503 | `gpu_no_disponible` | `POST /api/procesamientos` | La GPU no responde, no tiene GPU o no tiene memoria suficiente |
| 504 | `tiempo_agotado` | `POST /api/procesamientos` | La GPU no respondió dentro del tiempo máximo |

Los errores de `POST /api/procesamientos` que llegan después de registrar la solicitud incluyen
`procesamientoId`. Un `codigo` como `error_procesamiento` puede corresponder a un `error` distinto en el
historial: en el historial se muestra el código que informó la GPU (por ejemplo `error_cuda`), y en la
respuesta de error, el código general.
