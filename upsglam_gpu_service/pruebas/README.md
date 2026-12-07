# Pruebas del servicio de GPU

Hay tres archivos de prueba en esta carpeta. Se corren desde `upsglam_gpu_service\`.

| Archivo | Qué prueba | Necesita |
|---|---|---|
| `validacion.py` | Kernels de GPU contra NumPy, con entradas pequeñas y los seis filtros completos | PyCUDA y una GPU NVIDIA |
| `test_ups_mezcla.py` | Regla de mezcla del filtro UPS en una imagen de tres píxeles | PyCUDA y una GPU NVIDIA |
| `prueba_api.py` | La API completa: filtros, tipos de imagen y errores | El servicio corriendo en `http://localhost:8000` (no necesita PyCUDA en el cliente) |

## 1. Requisitos

- Python 3.12 y el entorno `.venv` de este servicio (lo gestiona `uv`, ver el README principal).
- GPU NVIDIA con controlador compatible con CUDA 12.9.
- Para los dos primeros archivos: PyCUDA debe cargar. Ver la sección 4.

Comprobación rápida de que pytest está listo:

```
.venv\Scripts\python.exe -c "import pytest, numpy, PIL; print('ok', pytest.__version__)"
```

Debe imprimir `ok 9.2.0`.

## 2. Pruebas de GPU (validacion.py y test_ups_mezcla.py)

Desde `upsglam_gpu_service\`:

```
.venv\Scripts\python.exe -m pytest pruebas\validacion.py pruebas\test_ups_mezcla.py
```

Cada prueba falla con `AssertionError` en la primera comprobación mala, y el mensaje dice cuál fue.

## 3. Prueba de la API (prueba_api.py)

Primero levanta el servicio. Con Docker:

```
docker build -t upsglam-gpu:0.1 .
docker run --rm --gpus all -p 8000:8000 upsglam-gpu:0.1
```

Comprueba que responde:

```
curl http://localhost:8000/api/salud
```

Luego, en otra terminal, desde `upsglam_gpu_service\` (PowerShell):

```
$env:URL_SERVICIO = "http://localhost:8000"
.venv\Scripts\python.exe -m pytest pruebas\prueba_api.py
```

Si `/api/salud` no responde, las pruebas se marcan como omitidas (no fallan). Revisa que el
servicio esté corriendo antes de leer el resultado.

Para probar otra dirección (por ejemplo, el contenedor en otro puerto), cambia `URL_SERVICIO`.

## 4. Estado en Windows (importante)

En esta PC, `pycuda` no carga desde el entorno de Windows. Al importarlo aparece:

```
ImportError: DLL load failed while importing _driver: Una directiva de Control de aplicaciones bloqueó este archivo.
```

Eso lo bloquea la directiva de control de aplicaciones de Windows, no el código del servicio.
Mientras eso siga así, `validacion.py` y `test_ups_mezcla.py` no corren nativamente aquí.

Opciones:
- Correr las pruebas de GPU dentro del contenedor Docker (con `--gpus all`).
- Permitir `_driver` en la directiva de Windows (lo decide el equipo, no el código).

`prueba_api.py` no depende de PyCUDA en el cliente, así que sí puede correr desde Windows
mientras el servicio esté arriba (en Docker o donde lo levantes).

## 5. Notas

- En `README.md` del servicio, los comandos usan `.venv/bin/python` (Linux). En Windows el
  intérprete está en `.venv\Scripts\python.exe`.
- El Dockerfile usa la base de Ubuntu 22.04 (RTX 5050). Para la GPU Pascal (MX230) hay una
  versión aparte en `history\Dockerfile.mx230-ubuntu24.04`.
