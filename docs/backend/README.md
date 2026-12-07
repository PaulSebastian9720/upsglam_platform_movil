# Backend de UPSGlam

El backend es la API REST de UPSGlam, escrita en Java 21 con Spring Boot 4.2 y Spring WebFlux. Recibe
las peticiones de la aplicación móvil, coordina Supabase (base de datos, Storage y validación de
sesiones) y envía las fotos al servicio de filtros en GPU.

Su código está en [upsglam_backend/](../../upsglam_backend/).

## Documentos

| Archivo | Contenido |
|---|---|
| [arquitectura.md](arquitectura.md) | Componentes, paquetes, capas, flujo de un procesamiento, concurrencia, tiempo real y contenedores |
| [api.md](api.md) | Visión general de la API: rutas, formato de errores, paginación y eventos en tiempo real |
| [api-perfiles.md](api-perfiles.md) | Perfiles, avatar y disponibilidad de nombres de usuario |
| [api-procesamientos.md](api-procesamientos.md) | Catálogo de filtros, procesamiento de fotos, historial y métricas |
| [api-social.md](api-social.md) | Publicaciones, me gusta, comentarios y seguidores |
| [seguridad.md](seguridad.md) | Validación de los tokens de Supabase, rutas públicas, propiedad de los datos y manejo de secretos |
| [configuracion.md](configuracion.md) | Variables de entorno, propiedades de `application.yaml`, imagen Docker, ejecución con Docker Compose o en local, y pruebas |
| [desarrollo.md](desarrollo.md) | Compilar, ejecutar y probar; organización del código, convenciones y manejo de errores |
| [servicio-gpu.md](servicio-gpu.md) | Servicio de filtros en GPU que usa el backend |

La base de datos, las tablas y Supabase Storage se describen en
[Base de datos y Supabase](../base_de_datos/supabase.md).
