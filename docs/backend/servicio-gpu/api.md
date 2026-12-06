# API del servicio de GPU

Parte de la documentación del [servicio de filtros en GPU](../servicio-gpu.md).

## 1. Interfaz REST

Base: `http://<host>:8000`. Toda respuesta lleva la cabecera `X-Request-Id`, igual al `id`
del cuerpo y al que aparece en los registros del servicio. La documentación interactiva, con
la que se puede probar cada ruta, está en `/docs`.

```bash
cd upsglam_gpu_service
.venv/bin/python src/main.py
```

| Método | Ruta | Uso |
|---|---|---|
| `POST` | `/api/procesar` | Aplica un filtro y devuelve el id y las métricas |
| `GET` | `/api/resultados/{id}` | Descarga la imagen procesada (JPEG) |
| `GET` | `/api/filtros` | Filtros y parámetros admitidos |
| `GET` | `/api/salud` | Estado de la GPU, la cola y los límites; 503 si no hay GPU |

### 1.1 `POST /api/procesar`

Petición `multipart/form-data`:

| Campo | Obligatorio | Valores |
|---|---|---|
| `imagen` | Sí | Archivo JPG, PNG o WEBP |
| `filtro` | Sí | `media`, `nitidez`, `laplaciano`, `relieve`, `ups`, `cromatica` |
| `nivel` | No | Solo `media`: `bajo`, `medio`, `fuerte` |
| `intensidad` | No | `nitidez` y `relieve`: 0 a 2; `laplaciano`: 3 a 10 |
| `variante` | No | Solo `cromatica`: `horizontal`, `vertical`, `extremo` |

Los parámetros omitidos toman el valor por defecto de la
[sección 1 de filtros.md](filtros.md#1-filtros). Los que el filtro no usa se ignoran (la
documentación interactiva envía todos los campos); `parametros`, en la respuesta, indica los
que se aplicaron.

Sobel ya no es un filtro público: `filtro=sobel` responde 422 (`parametro_invalido`). Su
kernel sigue en el servicio porque UPS lo usa internamente; ver la nota al inicio de
[filtros.md](filtros.md#1-filtros).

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

- `metricas` contiene lo que exige la rúbrica. Cuando el filtro lanza varios kernels,
  `hilos_lanzados` y `ms_kernel` son la suma y `kernels` detalla cada uno.
- `tiempos_ms.gpu` incluye copias, kernels y los pasos en CPU del filtro; `total` abarca toda
  la solicitud.
- `parametros` devuelve los valores aplicados, incluidos los valores por defecto.
- `ancho` y `alto` corresponden a la imagen ya girada según su orientación EXIF.

### 1.2 `GET /api/resultados/{id}`

Devuelve la imagen en JPEG (calidad 92): en color para Media, Nitidez, Relieve, UPS y
Cromática, y en gris para Laplaciano. El resultado se borra a los `TTL_MIN` minutos; después
la ruta responde 404.

### 1.3 Uso desde el backend Java

El backend envía la foto con `WebClient` (multipart), lee el JSON y, con el `id`, descarga
la imagen para guardarla en Supabase Storage. Ante 429 puede reintentar tras unos segundos;
ante 503 o 507 no tiene sentido reintentar de inmediato.

## 2. Límites y errores

El servicio no redimensiona la imagen. La aplicación móvil reduce el lado mayor a 2560 px
antes de enviarla; el servicio acepta cualquier imagen dentro de los límites siguientes,
definidos en `src/config.py`, hasta `MAX_LADO`.

| Variable | Valor por defecto | Respuesta al excederlo |
|---|---|---|
| `MAX_MB` | 25 MB | 413 |
| `MIN_LADO` | 64 px | 422 |
| `MAX_LADO` | 12 000 px | 413 |
| `MAX_PIXELES` | 50 000 000 | 413 |
| `MAX_COLA` | 4 solicitudes | 429 |
| `TTL_MIN` | 10 min | El resultado se elimina |
| `BLOQUE` | 16 | — |

Los servicios lanzan `ErrorServicio` con un código de texto; `main.py` lo traduce a HTTP
con la tabla `ESTADOS_HTTP`.

| HTTP | Código (`error`) | Causa |
|---|---|---|
| 413 | `archivo_muy_grande` | El archivo pesa más de `MAX_MB` |
| 413 | `lado_excedido` | Un lado pasa de `MAX_LADO` |
| 413 | `pixeles_excedidos` | Ancho × alto pasa de `MAX_PIXELES` |
| 415 | `formato_no_admitido` | No es JPG, PNG ni WEBP (el formato se lee del contenido, no de la extensión) |
| 415 | `imagen_danada` | El archivo está incompleto o no se pueden leer sus píxeles |
| 422 | `imagen_muy_pequena` | Un lado mide menos de `MIN_LADO` |
| 422 | `filtro_desconocido` | El filtro no existe |
| 422 | `parametro_invalido` | Parámetro fuera de rango o con tipo equivocado |
| 404 | `resultado_no_encontrado` | El id no existe o el resultado ya se borró |
| 429 | `cola_llena` | Hay `MAX_COLA` solicitudes en curso |
| 503 | `gpu_no_disponible` | No se pudo iniciar CUDA |
| 507 | `memoria_gpu_insuficiente` | La imagen no cabe en la memoria libre de la GPU |
| 500 | `error_cuda`, `error_interno` | Falla inesperada |

Cuerpo de todos los errores:

```json
{
  "id": "6c67442aaa9b4838894b1eba38dc9d11",
  "estado": "error",
  "error": "pixeles_excedidos",
  "detalle": "La imagen tiene 50,400,000 píxeles; el máximo es 50,000,000",
  "metricas": null
}
```

`metricas` es `null` porque la solicitud falló antes de lanzar los kernels.
