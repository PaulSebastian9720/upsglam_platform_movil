# Servicio de filtros en GPU

El servicio de filtros aplica a las fotos de UPSGlam seis filtros de imagen ejecutados en la
GPU. Está escrito en Python con FastAPI y PyCUDA, y expone una API REST.

El código está en [`upsglam_gpu_service/`](../../upsglam_gpu_service/) y su guía de uso en
[su README](../../upsglam_gpu_service/README.md).

## Qué hace dentro de UPSGlam

El backend Java es el único cliente del servicio. Lo llama por HTTP con la dirección que
indica `GPU_URL` (ver [configuración](configuracion.md)); en Docker Compose esa dirección es
`http://gpu:8000`, dentro de la red interna. La aplicación móvil no habla con el servicio: envía
la foto al backend, que la reenvía aquí, y guarda el resultado en Supabase Storage (ver
[arquitectura](../arquitectura.md) y [API del backend](../api.md)).

```mermaid
sequenceDiagram
    participant B as Backend Java
    participant A as API FastAPI
    participant C as Cola (1 hilo)
    participant G as Motor GPU
    B->>A: POST /api/procesar (foto + filtro)
    A->>C: validar y encolar
    C->>G: decodificar, aplicar kernels, codificar JPEG
    G-->>C: imagen y métricas
    C-->>A: resultado guardado con su id
    A-->>B: JSON con id, métricas y url_resultado
    B->>A: GET /api/resultados/{id}
    A-->>B: imagen JPEG
```

## Los seis filtros

| Filtro | Qué hace | Parámetro |
|---|---|---|
| Media | Desenfoque por promedio de vecinos | `nivel`: bajo, medio, fuerte |
| Nitidez | Realza los contornos | `intensidad` de 0 a 2 |
| Laplaciano | Dibuja los bordes en gris | `intensidad` de 3 a 10 |
| Relieve | Efecto de grabado | `intensidad` de 0 a 2 |
| UPS | Convierte la foto en un degradado azul y amarillo con bordes | Ninguno |
| Cromática | Separa rojo y azul para simular aberración cromática | `variante`: horizontal, vertical, extremo |

El detalle de cada uno está en [filtros.md](servicio-gpu/filtros.md).

## Cómo encaja con el backend

Una solicitud pasa por cuatro etapas:

1. La API valida la imagen (formato, tamaño y dimensiones) y los parámetros.
2. La solicitud ocupa un lugar en la cola. Solo se procesa una a la vez en la GPU, y si la
   cola está llena se responde 429.
3. El motor copia la imagen a la GPU, lanza uno o varios kernels, y devuelve la imagen a la CPU.
4. La imagen se guarda como JPEG con un `id`. El backend lee el JSON de la respuesta y pide la
   imagen con `GET /api/resultados/{id}`. Los resultados se borran a los pocos minutos.

Los códigos de error, con su estado HTTP, están en [api.md](servicio-gpu/api.md#3-errores).

## Entorno de ejecución

El servicio se midió en un portátil con GeForce RTX 5050 Laptop (8151 MiB, capacidad de cómputo
12.0) y controlador NVIDIA 621.14.

| Componente | Versión |
|---|---|
| Imagen base | `nvidia/cuda:12.9.1`, Ubuntu 22.04 |
| NVRTC | `nvidia-cuda-nvrtc-cu12` 12.9.86 |
| Python | 3.12 |
| PyCUDA | 2026.1 |
| FastAPI / Uvicorn | 0.165.0 / 0.54.0 |
| NumPy / Pillow | 2.5.5 / 13.0.0 |

El detalle de la compilación de kernels y de la memoria de la GPU
está en [ejecucion.md](servicio-gpu/ejecucion.md).

## Mapa de la documentación

| Documento | Contenido |
|---|---|
| [filtros.md](servicio-gpu/filtros.md) | Los seis filtros, sus parámetros y un ejemplo de cálculo |
| [ejecucion.md](servicio-gpu/ejecucion.md) | Kernels, compilación con NVRTC, memoria, cola y métricas |
| [api.md](servicio-gpu/api.md) | Rutas, campos, respuestas, errores y límites |
| [validacion.md](servicio-gpu/validacion.md) | Pruebas, cómo levantar el servicio con Docker o en local |

## Mapa del código

```
upsglam_gpu_service/
  src/
    main.py               Aplicación FastAPI: rutas y traducción de errores a HTTP
    config.py             Límites y ajustes, cada uno con variable de entorno
    filtros.py            Máscaras, parámetros de cada filtro y la clase Pasos
    modelos.py            Estructuras internas y modelos de respuesta
    errores.py            ErrorServicio: código de texto, sin HTTP
    servicios/
      procesamiento.py    Validación, cola de la GPU y archivos de resultado
    gpu/
      motor.py            Contexto CUDA, memoria, lanzamientos y medición
      kernels.py          Código CUDA de los kernels, como texto
      compilador.py       Compilación de los kernels con NVRTC
    utils/
      imagen.py           Conversión a RGB y gris, valor absoluto, 8 bits y JPEG
  pruebas/
    validacion.py         Kernels y filtros contra una referencia en NumPy
    prueba_api.py         Prueba de la API con el servicio en ejecución
    test_ups_mezcla.py    Regla de mezcla del efecto UPS
  consulta_gpu.py         Muestra las características de la GPU y prueba un kernel
  Dockerfile              Imagen del servicio
  pyproject.toml          Dependencias y versión de Python (3.12)
```

Las capas tienen una dependencia en un solo sentido: `main.py` llama a `servicios/`, y
`servicios/` llama a `gpu/` y a `filtros.py`. Ninguna capa interna conoce HTTP. El
directorio `history/` guarda versiones anteriores del `Dockerfile`; no se usa para construir.
