# Documentación del backend

Backend integrador de UPSGlam, escrito en Java con Spring WebFlux, y su relación con el
servicio de filtros en GPU.

| Archivo | Contenido |
|---|---|
| [arquitectura.md](arquitectura.md) | Componentes, paquetes, capas, flujo de un procesamiento, concurrencia y tiempo real |
| [api.md](api.md) | Contrato REST: rutas, cuerpos, respuestas, paginación por cursor, errores y eventos |
| [seguridad.md](seguridad.md) | Validación del token de Supabase, rutas públicas y propiedad de los datos |
| [configuracion.md](configuracion.md) | Variables de entorno, Docker Compose, ejecución local y pruebas |
| [servicio-gpu.md](servicio-gpu.md) | Servicio de filtros en GPU (Python, FastAPI y PyCUDA) |

El modelo relacional, las políticas y Storage se describen en
[Base de datos y Supabase](../base_de_datos/supabase.md). Las convenciones **No implementado** y
**Pendiente de definición** son las de las [reglas del frontend](../frontend/reglas/README.md).
