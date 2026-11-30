# Servicio de filtros en GPU

## 1. Propósito y alcance

El servicio de filtros aplica a las fotografías de UPSGlam seis filtros de procesamiento de
imagen ejecutados en GPU. Está escrito en Python con FastAPI y PyCUDA, y expone una interfaz
REST que consume exclusivamente el backend Java (Spring WebFlux). La aplicación móvil no se
comunica con este servicio.

El código fuente se encuentra en [`upsglam_gpu_service/`](../../upsglam_gpu_service/).

Ante una contradicción entre fuentes, el orden de prioridad es el siguiente:

1. El enunciado del proyecto y su rúbrica.
2. Esta documentación.
3. La práctica 03 (`Portfolio_Parallel_Computing/03_Aplicacion_computo_paralelo_badado_docker_pycuda`),
   que sirve de referencia, pero no es un estándar obligatorio.

## 2. Entorno de ejecución

| GPU | Memoria | Capacidad de cómputo |
|---|---|---|
| GeForce MX230 | 4 GB | 6.1 |
| GeForce RTX 5050 Laptop | 8 GB | 12.0 |

Los kernels se compilan en tiempo de ejecución con NVRTC 12.9 (paquete
`nvidia-cuda-nvrtc-cu12`) y se cargan con `pycuda.driver.module_from_buffer`. No se emplea
`SourceModule`, porque requiere `nvcc` y la versión instalada en el sistema (CUDA 13) ya no
genera código para la arquitectura Pascal. Con NVRTC el mismo código funciona en ambos
equipos, dentro y fuera de Docker.

## 3. Arquitectura

```
upsglam_gpu_service/
  src/
    main.py               Aplicación FastAPI, rutas y traducción de errores a HTTP
    config.py             Parámetros configurables por variable de entorno
    modelos.py            Estructuras de datos y respuestas de la API
    errores.py            ErrorServicio, con código de texto y sin estado HTTP
    filtros.py            Definición de los filtros y clase Pasos
    servicios/
      procesamiento.py    Validación, cola de la GPU, resultados temporales
    gpu/
      kernels.py          Código CUDA de los kernels, como texto
      compilador.py       Compilación de los kernels a PTX con NVRTC
      motor.py            Contexto CUDA, memoria, lanzamientos y medición
    utils/
      imagen.py           Normalización a RGB, gris, valor absoluto, 8 bits, JPEG
  pruebas/
    validacion.py         Validación de kernels y filtros contra NumPy
    prueba_api.py         Prueba de la API con el servicio en ejecución
```

El servicio se organiza en capas con dependencias en un solo sentido:

- `main.py` define las rutas: recibe la petición, llama al servicio y arma la respuesta.
  No accede a la GPU ni contiene reglas del negocio.
- Los servicios validan, encolan, aplican el filtro y administran archivos. No manejan
  nada de HTTP: ni peticiones, ni respuestas, ni códigos de estado.
- El módulo `gpu/` ejecuta kernels y no conoce los filtros ni HTTP.
- Las estructuras de datos se agrupan en `modelos.py`, sin un archivo por modelo.

### 3.1 Reparto entre CPU y GPU

Todas las convoluciones y transformaciones de píxeles que definen un filtro se ejecutan en
GPU. La CPU se limita a preparar la entrada y entregar la salida:

- Pillow abre la imagen y la convierte a RGB o a escala de grises.
- NumPy calcula el valor absoluto, redondea, recorta al intervalo 0–255 y convierte a 8 bits.

Cada paso de un filtro cumple el mismo contrato: recibe un arreglo de NumPy y sus parámetros,
devuelve otro arreglo y registra sus mediciones en un objeto `Medidas`. La clase `Pasos` de
`src/filtros.py` es el único lugar donde se asigna a cada paso su implementación. Para
trasladar un paso entre CPU y GPU basta con modificar esa asignación; los filtros, los
servicios y la API no cambian.

## 4. Documentación por tema

El resto de la documentación del servicio se divide en los documentos siguientes.

| Documento | Contenido |
|---|---|
| [filtros.md](servicio-gpu/filtros.md) | Los seis filtros, dónde actúa cada parámetro y ejemplo de cálculo |
| [ejecucion.md](servicio-gpu/ejecucion.md) | Kernels, configuración de lanzamiento, bordes, memoria, concurrencia y métricas por solicitud |
| [api.md](servicio-gpu/api.md) | Interfaz REST, límites y errores |
| [validacion.md](servicio-gpu/validacion.md) | Validación y normas para modificar el servicio |
