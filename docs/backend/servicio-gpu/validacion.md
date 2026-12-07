# Validación y ejecución del servicio de GPU

Parte de la documentación del [servicio de filtros en GPU](../servicio-gpu.md). Este documento
explica cómo levantar el servicio, qué prueban los scripts de `upsglam_gpu_service/` y qué queda
sin cubrir.

## 1. Scripts de prueba

| Script | Qué hace | Necesita GPU | Necesita el servicio en marcha |
|---|---|---|---|
| `consulta_gpu.py` | Muestra las características de la GPU y ejecuta un kernel de prueba | Sí | No |
| `pruebas/validacion.py` | Compara kernels y filtros con una referencia en NumPy | Sí | No |
| `pruebas/prueba_api.py` | Prueba la API completa con peticiones HTTP reales | Sí (en el servidor) | Sí |
| `pruebas/test_ups_mezcla.py` | Comprueba la regla de mezcla del efecto UPS | Sí | No |

Las tres de `pruebas/` se ejecutan con `pytest`, que instala el grupo `dev`. `consulta_gpu.py` solo
muestra información.

## 2. Levantar el servicio

La instalación de PyCUDA requiere las cabeceras de CUDA del paquete `nvidia-cuda-runtime-cu12`,
que el grupo `dev` de `pyproject.toml` instala. Los pasos exactos están en el
[README del servicio](../../../upsglam_gpu_service/README.md#instalación).

Con el entorno listo, en la carpeta `upsglam_gpu_service/`:

| Sistema | Comando |
|---|---|
| Windows | `.venv\Scripts\python.exe src\main.py` |
| Linux | `.venv/bin/python src/main.py` |

Con `uv`, también sirve `uv run python src/main.py`. El servicio escucha en
`http://localhost:8000`, y la documentación interactiva está en `/docs`.

Con Docker, desde la misma carpeta:

```bash
docker build -t upsglam-gpu:0.1 .
docker run --rm --gpus all -p 8000:8000 upsglam-gpu:0.1
```

`--gpus all` requiere NVIDIA Container Toolkit. En Windows, Docker Desktop con WSL 2. El
controlador NVIDIA lo aporta el equipo anfitrión; la imagen no lo incluye.

### Diferencias entre Docker y Windows local

| Aspecto | Docker | Windows local |
|---|---|---|
| Sistema | Ubuntu 22.04 (imagen base de CUDA 12.9) | Windows 11 |
| Ruta de NVRTC | `lib/libnvrtc.so*` del paquete, se carga directamente | `bin/nvrtc64_*.dll` del paquete; la carpeta `bin` se añade al `PATH` |
| Carpeta de resultados | `/tmp/resultados` (variable `DIR_RESULTADOS`) | Carpeta temporal del sistema, más `upsglam_resultados` |
| Usuario | `app`, creado en la imagen; el servicio no corre como root | El de la sesión |
| Arranque | `CMD ["python", "src/main.py"]` | `python src\main.py` |

La lógica de compilación es la misma en los dos casos: solo cambia dónde está la biblioteca
NVRTC. Ver [ejecucion.md](ejecucion.md#2-compilación-con-nvrtc).

El `Dockerfile` activa la base de Ubuntu 22.04. La base de Ubuntu 24.04 está en el archivo
`history/Dockerfile.mx230-ubuntu24.04`, con su motivo.

## 3. `consulta_gpu.py`

Muestra la capacidad de cómputo, la memoria, los multiprocesadores, las dimensiones máximas de
bloque y malla, y la memoria libre de cada GPU. Después compila un kernel pequeño que multiplica
por 2 un millón de números y comprueba el resultado.

Sirve para confirmar que el controlador, CUDA y NVRTC funcionan antes de levantar el servicio. No
pasa por `src/` y tiene su propia copia del cargador de NVRTC.

```bash
uv run python consulta_gpu.py
```

## 4. `pruebas/validacion.py`

Prueba el motor de GPU sin HTTP. Tiene tres grupos de comprobaciones:

1. **Resultados conocidos.** Una foto plana, un escalón vertical y un impulso. Se conoce el
   resultado a mano: la foto plana no cambia con ningún filtro, el escalón da 800 en las dos
   columnas del borde con Sobel vertical, y el impulso se reparte en 255/9 con la media 3×3.
2. **Cada kernel contra NumPy.** Convolución RGB con máscaras de 3, 9 y 21; convolución gris con
   gaussiano y Laplaciano; Sobel en sus tres direcciones; colores UPS; y cromática en sus tres
   variantes. Se usan tamaños que no son múltiplos del bloque: 1×1, 5×7, 16×16, 17×33 y 40×23.
   La tolerancia es 0,02 sobre la escala de 0 a 255, antes del recorte (en la convolución RGB se
   multiplica por k).
3. **Los seis filtros completos, en 8 bits**, contra la misma cadena en NumPy. La tolerancia es de
   1 nivel, por el redondeo. También comprueba que cada lanzamiento cubra la imagen y que tenga
   tiempo medido.

```bash
uv run pytest pruebas/validacion.py pruebas/test_ups_mezcla.py
```

**Limitaciones.** La referencia en NumPy usa las mismas constantes de `filtros.py` (máscaras,
gaussiano, fuerza de UPS). Así comprueba que la GPU hace lo mismo que NumPy, pero no que las
máscaras sean las adecuadas para el efecto que se busca. Tampoco mide rendimiento real ni prueba
la memoria (507).

## 5. `pruebas/prueba_api.py`

Prueba la API con el servicio en marcha. La dirección es `http://localhost:8000` o la de la variable
`URL_SERVICIO`. Si el servicio no responde, las pruebas se marcan como omitidas.

```bash
uv run pytest pruebas/prueba_api.py
```

Cubre:

- `/api/salud` responde 200 con GPU disponible.
- Los seis filtros: estado 200, métricas (bloque, malla, hilos, tiempo de kernel), y descarga del
  resultado como JPEG del tamaño correcto.
- Tipos de entrada: PNG RGB, PNG de 16 bits en gris, PNG con transparencia, PNG con paleta, JPG en
  gris, JPG CMYK, WEBP, y JPG con orientación EXIF (las dimensiones se intercambian).
- Errores 415 (no es imagen, formato GIF, imagen cortada), 422 (imagen pequeña, filtro sobel
  retirado, intensidad fuera de rango o no numérica), 413 (peso, lado y píxeles excedidos), 404 (resultado
  inexistente) y 429 (con tres veces `MAX_COLA` peticiones simultáneas).
- Los parámetros que el filtro no usa se ignoran.
- Solicitudes simultáneas: cada una tiene su identificador y recibe su propio resultado.

No cubre:

- 503 y 507. El 503 se comprueba iniciando el servicio con `CUDA_VISIBLE_DEVICES=""`. El 507 no
  tiene prueba.
- Error 500 por CUDA y el borrado de resultados por `TTL_MIN`.
- Cualquier llamada desde el backend. La integración se prueba desde el backend, no aquí.

## 6. Qué no está cubierto en general

- Estas pruebas no miden rendimiento ni carga. Las métricas de las respuestas sirven para observar,
  no para afirmar cifras.
- Las pruebas corren en la máquina con GPU que se use en ese momento. No hay una comparación
  automática entre el equipo de desarrollo y el de demostración.
