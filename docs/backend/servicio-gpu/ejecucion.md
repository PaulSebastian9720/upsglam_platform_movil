# Ejecución en GPU

Parte de la documentación del [servicio de filtros en GPU](../servicio-gpu.md). Este documento
explica cómo se compilan y se lanzan los kernels, cómo se usa la memoria y qué miden las
métricas. El código está en `src/gpu/`.

## 1. Kernels

Los kernels están escritos en CUDA C dentro de `src/gpu/kernels.py`. Hay cinco, y cada uno
hace una sola tarea:

| Kernel | Entrada | Salida | Lo usan |
|---|---|---|---|
| `convolucion_rgb` | 3 canales | 3 canales | Media, Nitidez, Relieve |
| `convolucion_gris` | 1 canal | 1 canal | Laplaciano (gaussiano y Laplaciano) |
| `sobel` | 1 canal | 1 canal | UPS (horizontal, vertical o ambas) |
| `colorear_ups` | Gris y bordes | 3 canales | UPS |
| `cromatica` | 3 canales | 3 canales | Cromática |

Los filtros encadenan kernels: el Laplaciano lanza `convolucion_gris` dos veces, y UPS lanza
`sobel` y después `colorear_ups`. Se prefiere un kernel por tarea a un kernel genérico con muchas
ramas.

## 2. Compilación con NVRTC

Los kernels no se compilan al construir la imagen. Se compilan cuando arranca el servicio, con
NVRTC (la biblioteca de compilación en tiempo de ejecución de CUDA), que viene como paquete de
Python (`nvidia-cuda-nvrtc-cu12`).

El motivo está en la docstring de `gpu/compilador.py`: `SourceModule` de PyCUDA llama a `nvcc`
del sistema, y el CUDA 13 instalado en el equipo de desarrollo ya no genera código para Pascal
(MX230, capacidad 6.1). Con NVRTC no hace falta `nvcc`, y el mismo código sirve en Docker y en
Windows.

El flujo es este:

1. `MotorGpu` lee la capacidad de cómputo de la GPU en tiempo de ejecución (por ejemplo 6.1 o 12.0).
2. `compilar_ptx` pasa el código a NVRTC con la opción `--gpu-architecture=compute_XY`, con XY
   igual a esa capacidad, y obtiene PTX.
3. PyCUDA carga el PTX con `module_from_buffer` y `get_function` obtiene cada kernel por su nombre.

El código no tiene la capacidad fijada, así que el mismo código compila para cualquier GPU
soportada. El controlador de NVIDIA traduce el PTX al código de la GPU concreta al cargarlo.

`compilador.py` busca la biblioteca de NVRTC en el paquete instalado:

| Sistema | Ruta buscada | Detalle |
|---|---|---|
| Linux (Docker) | `nvidia/cuda_nvrtc/lib/libnvrtc.so*` | Se carga directamente |
| Windows (local) | `nvidia/cuda_nvrtc/bin/nvrtc64_*.dll` | La carpeta `bin` se añade al `PATH` y a `add_dll_directory`, porque `nvrtc-builtins64_*.dll` se busca por el `PATH` |

Las variantes `nvrtc64_*.alt.dll` se descartan.

Al arrancar, `ServicioFiltros` ejecuta cada filtro una vez sobre una imagen de 64×64. Así el
contexto, la compilación y la carga de los módulos no se suman a la primera solicitud. Los tiempos
quedan en `/api/salud`: `ms_contexto`, `ms_compilacion` y `ms_calentamiento`.

## 3. Lanzamiento

- Cada lanzamiento usa bloques bidimensionales de 16×16 hilos (`BLOQUE`), con un hilo por píxel.
- La malla tiene `ceil(ancho / 16)` por `ceil(alto / 16)` bloques. Los hilos fuera de la imagen
  salen sin escribir.
- Las imágenes se pasan a la GPU como `float32` con valores de 0 a 255. Los colores van
  intercalados (R, G, B por píxel).
- Los argumentos escalares se pasan como `np.int32` o `np.float32`, porque PyCUDA no los
  convierte solo.

## 4. Bordes

Cuando la máscara sale de la imagen, el vecino toma el valor del píxel más cercano dentro de ella
(se repite el borde). Los kernels `sobel` y `cromatica` aplican la misma regla. Así la orilla no se
oscurece, y una foto plana sigue igual de plana después de cualquier convolución.

## 5. Memoria

- **Máscara en memoria constante.** Las convoluciones guardan su máscara en `__constant__`, con
  hasta 21×21 coeficientes. `_copiar_mascara` la copia antes de cada lanzamiento y rechaza
  máscaras que no sean cuadradas, impares o mayores que 21.
- **Sin máscara.** `sobel`, `colorear_ups` y `cromatica` no usan la memoria constante. Sus
  parámetros (dirección, fuerza o variante) van como argumentos del kernel.
- **Datos intermedios en la GPU.** Cuando un filtro encadena kernels, la salida de uno es la
  entrada del siguiente sin volver a la CPU.
- **Búferes con NaN.** Cada búfer nuevo se llena con `0xFF`, que en `float32` es NaN. Así un
  píxel que ningún hilo escribió se detecta en la validación en lugar de pasar en silencio.
- **Liberación.** `_Memoria` libera todas las reservas al salir de cada llamada, también si un
  kernel falla.
- **Comprobación previa.** Antes de reservar, la solicitud calcula `alto × ancho × 24` bytes (la
  entrada y la salida en `float32`, RGB) y compara con el 90 % de la memoria libre. Si no cabe,
  responde 507 sin intentar el filtro.

## 6. Cola y concurrencia

Toda la GPU se usa desde un único hilo (`ThreadPoolExecutor` con `max_workers=1`). El contexto
CUDA queda activo en ese hilo, así que todas las llamadas a la GPU deben salir de él.

Cada solicitud ocupa un lugar en la cola desde que se acepta hasta que su resultado queda
guardado. Con `MAX_COLA` (4 por defecto) lugares ocupados, la siguiente recibe 429. La decodificación
del JPEG o PNG y la codificación del resultado corren fuera de ese hilo, en el pool por defecto
de asyncio; solo el filtro corre en la GPU.

## 7. Métricas

Cada respuesta de `POST /api/procesar` trae las métricas. Los campos están descritos en
[api.md](api.md#11-post-apiprocesar). Su significado:

| Métrica | Qué mide |
|---|---|
| `metricas.bloque` | Hilos por bloque en X, Y, Z (siempre 16×16×1) |
| `metricas.grid` | Bloques en X e Y del primer kernel |
| `metricas.hilos_lanzados` | Suma de `bloque × grid` de todos los kernels. Incluye los hilos de la orilla que salen sin escribir |
| `metricas.kernels[].ms` | Tiempo de un kernel, con eventos CUDA |
| `metricas.ms_kernel` | Suma del tiempo de todos los kernels. Los kernels corren en serie en el mismo flujo |
| `metricas.ms_cpu_gpu` | Suma de las copias de la CPU a la GPU |
| `metricas.ms_gpu_cpu` | Suma de las copias de la GPU a la CPU |
| `tiempos_ms.decodificacion` | Abrir la imagen, validarla y convertirla a RGB de 8 bits |
| `tiempos_ms.cola` | Desde que la solicitud se envía al hilo de la GPU hasta que empieza a ejecutarse |
| `tiempos_ms.gpu` | Todo el filtro en el hilo de la GPU: comprobación de memoria, copias, kernels y los pasos de CPU del filtro |
| `tiempos_ms.codificacion` | Guardar el resultado como JPEG |
| `tiempos_ms.total` | Desde el inicio de la validación hasta el final de la codificación. No incluye la lectura del archivo subido |

`ms_kernel` y las copias se miden con eventos CUDA, así que reflejan el tiempo en la GPU, no el
tiempo de la pared. `tiempos_ms.gpu` incluye además el trabajo de CPU de cada filtro (conversión a
gris, valor absoluto y paso a 8 bits), por eso siempre es mayor o igual que `ms_kernel` más las
copias.
