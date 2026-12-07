# API del servicio de GPU

Parte de la documentación del [servicio de filtros en GPU](../servicio-gpu.md). Este documento
describe el contrato HTTP tal como lo implementa `src/main.py`.

## 1. Rutas

Base: `http://<host>:8000` (`PUERTO` cambia el puerto). Desde fuera de Docker, el servicio
local escucha en `http://localhost:8000`.

| Método | Ruta | Uso |
|---|---|---|
| `POST` | `/api/procesar` | Aplica un filtro a una foto y devuelve el `id` y las métricas |
| `GET` | `/api/resultados/{id}` | Descarga la imagen procesada en JPEG |
| `GET` | `/api/filtros` | Lista los filtros y sus parámetros |
| `GET` | `/api/salud` | Estado de la GPU, de la cola y de los límites |

La documentación interactiva, con la que se puede probar cada ruta, está en `/docs`.

Todas las respuestas, también los errores, llevan la cabecera `X-Request-Id`. Su valor es igual
al campo `id` del cuerpo y al que aparece en los registros del servicio.

### 1.1 `POST /api/procesar`

Petición `multipart/form-data`:

| Campo | Obligatorio | Valores |
|---|---|---|
| `imagen` | Sí | Archivo JPG, PNG o WEBP |
| `filtro` | Sí | `media`, `nitidez`, `laplaciano`, `relieve`, `ups`, `cromatica` |
| `nivel` | No | Solo para `media`: `bajo`, `medio` (por defecto), `fuerte` |
| `intensidad` | No | `nitidez` y `relieve`: de 0 a 2 (por defecto 1). `laplaciano`: de 3 a 10 (por defecto 6) |
| `variante` | No | Solo para `cromatica`: `horizontal` (por defecto), `vertical`, `extremo` |

Un parámetro que el filtro no usa se ignora. Así, `nivel` enviado con `filtro=ups` no da error
y no aparece en la respuesta. Los valores por defecto se describen en
[filtros.md](filtros.md#1-resumen).

El campo `filtro` acepta solo los seis nombres de la tabla. Sobel ya no es un filtro público: con
`filtro=sobel` la API responde 422 (`parametro_invalido`). Su kernel sigue en el código porque
UPS lo usa internamente.

Respuesta 200:

```json
{
  "id": "0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f",
  "estado": "ok",
  "filtro": "laplaciano",
  "parametros": {"intensidad": 6.0},
  "ancho": 1920,
  "alto": 1280,
  "metricas": {
    "bloque": [16, 16, 1],
    "grid": [120, 80],
    "hilos_lanzados": 4915200,
    "ms_kernel": 4.46,
    "ms_cpu_gpu": 3.3,
    "ms_gpu_cpu": 3.2,
    "kernels": [
      {"kernel": "convolucion_gris", "bloque": [16, 16, 1], "grid": [120, 80], "hilos": 2457600, "ms": 1.1},
      {"kernel": "convolucion_gris", "bloque": [16, 16, 1], "grid": [120, 80], "hilos": 2457600, "ms": 3.36}
    ]
  },
  "tiempos_ms": {"decodificacion": 46.3, "cola": 0.1, "gpu": 37.2, "codificacion": 11.0, "total": 94.8},
  "url_resultado": "/api/resultados/0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f"
}
```

Los valores de este ejemplo son ilustrativos.

| Campo | Significado |
|---|---|
| `parametros` | Valores aplicados, incluidos los que tomaron el valor por defecto |
| `ancho`, `alto` | Tamaño de la imagen ya girada según su orientación EXIF |
| `metricas.bloque`, `metricas.grid` | Bloque y malla del primer kernel; en los filtros de varios kernels, la misma malla |
| `metricas.hilos_lanzados`, `metricas.ms_kernel` | Suma de todos los kernels del filtro |
| `metricas.kernels` | Un elemento por lanzamiento, en orden de ejecución |
| `tiempos_ms` | Tiempos de la solicitud; el significado de cada uno está en [ejecucion.md](ejecucion.md#7-métricas) |
| `url_resultado` | Ruta para descargar la imagen con `GET` |

### 1.2 `GET /api/resultados/{id}`

Devuelve la imagen como `image/jpeg` con calidad 92 y el nombre `upsglam_{id}.jpg`. Media,
Nitidez, Relieve, UPS y Cromática devuelven color; Laplaciano devuelve escala de grises.

El `id` debe tener 32 caracteres hexadecimales. Si no tiene ese formato, o si el resultado no
existe o ya se borró, la ruta responde 404 (`resultado_no_encontrado`). Los resultados se
guardan `TTL_MIN` minutos (10 por defecto). La limpieza corre cada 60 segundos, así que el
borrado ocurre entre `TTL_MIN` y `TTL_MIN` más un minuto después de crearse el resultado.

### 1.3 `GET /api/filtros`

Devuelve, para cada filtro, sus parámetros con su tipo, sus valores y su valor por defecto.
Sobel no aparece en la lista.

### 1.4 `GET /api/salud`

Responde 200 si la GPU está disponible y 503 si no. El cuerpo tiene la misma forma en los dos
casos:

| Campo | Contenido |
|---|---|
| `gpu_disponible` | `true` o `false` |
| `error` | Motivo de la falla al iniciar CUDA, o `null` |
| `gpu` | Nombre, capacidad de cómputo, memoria total y libre, versión del controlador, de PyCUDA y tiempos de arranque. Es `null` si no hay GPU |
| `cola` | Solicitudes en curso (`pendientes`), límite (`maximo`), atendidas y rechazadas |
| `limites` | `max_mb`, `min_lado`, `max_lado` y `max_pixeles` vigentes |

Si la GPU no está disponible, el servicio sigue en marcha: `/api/salud` responde 503 y las
solicitudes de procesamiento responden 503 (`gpu_no_disponible`).

## 2. Límites

El servicio no redimensiona las fotos. La aplicación móvil reduce el lado mayor a 2560 px antes de
enviarla; el servicio acepta cualquier imagen dentro de estos límites.

| Variable | Por defecto | Qué limita | Respuesta si se excede |
|---|---|---|---|
| `MAX_MB` | 25 | Peso del archivo | 413 `archivo_muy_grande` |
| `MIN_LADO` | 64 px | Lado más corto | 422 `imagen_muy_pequena` |
| `MAX_LADO` | 12 000 px | Lado más largo | 413 `lado_excedido` |
| `MAX_PIXELES` | 50 000 000 | Ancho por alto | 413 `pixeles_excedidos` |
| `MAX_COLA` | 4 | Solicitudes en curso (incluida la que se procesa) | 429 `cola_llena` |
| `TTL_MIN` | 10 | Minutos que vive un resultado | 404 al pedirlo |

Los valores se cambian con variables de entorno. `config.py` es el único lugar donde se leen.

## 3. Errores

Cada error tiene un código de texto (`error`) y un estado HTTP. Las causas se traducen en
`main.py` con la tabla `ESTADOS_HTTP`.

| HTTP | `error` | Causa |
|---|---|---|
| 413 | `archivo_muy_grande` | El archivo pesa más de `MAX_MB` |
| 413 | `lado_excedido` | Un lado pasa de `MAX_LADO` |
| 413 | `pixeles_excedidos` | Ancho por alto pasa de `MAX_PIXELES` |
| 415 | `formato_no_admitido` | El contenido no es JPG, PNG ni WEBP. El formato se lee del contenido, no de la extensión |
| 415 | `imagen_danada` | La imagen está incompleta o sus píxeles no se pueden leer |
| 422 | `imagen_muy_pequena` | Un lado mide menos de `MIN_LADO` |
| 422 | `parametro_invalido` | Filtro desconocido, parámetro fuera de rango, de tipo incorrecto o un valor no admitido |
| 404 | `resultado_no_encontrado` | El `id` no existe, no tiene el formato correcto o ya se borró |
| 429 | `cola_llena` | Ya hay `MAX_COLA` solicitudes en curso |
| 503 | `gpu_no_disponible` | CUDA no se pudo iniciar |
| 507 | `memoria_gpu_insuficiente` | La imagen no cabe en la memoria libre de la GPU |
| 500 | `error_cuda` | Error de CUDA durante un filtro |
| 500 | `error_interno` | Error no previsto |

Un filtro desconocido no llega a la validación interna: FastAPI rechaza el valor de `filtro` antes
y la respuesta es `parametro_invalido`. El código `filtro_desconocido` existe, pero solo se
produce al llamar a la validación desde Python, no por HTTP.

Cuerpo de un error:

```json
{
  "id": "6c67442aaa9b4838894b1eba38dc9d11",
  "estado": "error",
  "error": "pixeles_excedidos",
  "detalle": "La imagen tiene 50,400,000 píxeles; el máximo es 50,000,000",
  "metricas": null
}
```

`metricas` vale `null` porque la solicitud falló antes de lanzar los kernels.

## 4. Ejemplos con curl

Procesar una foto con el filtro de nitidez:

```bash
curl -s -X POST http://localhost:8000/api/procesar \
  -F "imagen=@foto.jpg" \
  -F "filtro=nitidez" \
  -F "intensidad=1.5"
```

Descargar el resultado, con el `id` de la respuesta anterior:

```bash
curl -s -o resultado.jpg http://localhost:8000/api/resultados/0d6f1c3e9b6a4f0e8f7d2a1b3c4d5e6f
```

Consultar el estado de la GPU:

```bash
curl -s http://localhost:8000/api/salud
```
