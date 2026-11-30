# Validación del servicio de GPU

Parte de la documentación del [servicio de filtros en GPU](../servicio-gpu.md).

## 1. Validación

```bash
cd upsglam_gpu_service
.venv/bin/python pruebas/validacion.py
```

La validación comprende tres grupos de pruebas:

1. Casos con resultado conocido: imagen uniforme, escalón e impulso.
2. Cada kernel comparado con una implementación de referencia en NumPy, en `float` y antes del
   recorte (tolerancia 0,02), con tamaños que no son múltiplos del bloque (1×1, 5×7, 17×33,
   40×23).
3. Los seis filtros completos comparados en 8 bits (tolerancia de 1 nivel).

La ejecución debe terminar con el mensaje `N/N correctas`.

Con el servicio en ejecución, `pruebas/prueba_api.py` prueba la API completa: los seis
filtros con sus métricas y la descarga del resultado; entradas PNG de 16 bits, con
transparencia, con paleta, en gris, CMYK, WEBP y JPG con orientación EXIF; y los errores 404,
413, 415, 422 y 429.

```bash
.venv/bin/python pruebas/prueba_api.py
```

Los errores 503 (sin GPU) y 413 por peso se comprueban a mano, iniciando una segunda
instancia con `CUDA_VISIBLE_DEVICES=""`, `PUERTO=8001` y `MAX_MB=1`. El 507 no tiene prueba
automática.

## 2. Normas para modificar el servicio

- Ningún paso de un filtro se ejecuta en CPU sin que así se asigne en la clase `Pasos`, y
  nunca como sustituto silencioso de la GPU.
- Los límites nuevos se declaran en `config.py`, y los parámetros de filtro en `PARAMETROS`
  de `filtros.py`.
- Todo cambio en un kernel o en un filtro debe pasar `pruebas/validacion.py` completo, y
  todo cambio en la API o en los servicios, `pruebas/prueba_api.py`.
- Un código de error nuevo se agrega a `ESTADOS_HTTP` en `main.py` y a la tabla de la
  [sección 2 de api.md](api.md#2-límites-y-errores).
- Esta documentación se actualiza junto con el cambio.
