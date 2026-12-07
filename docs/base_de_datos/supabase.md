# Base de datos y Supabase

UPSGlam usa Supabase como servicio externo para tres funciones: **Auth** (registro, inicio y
cierre de sesión con correo y contraseña), **PostgreSQL** (datos de usuarios, historial,
publicaciones y métricas) y **Storage** (imágenes originales, resultados y avatares). Supabase
no se ejecuta en contenedores: el proyecto vive en la nube y el repositorio solo guarda su
configuración reproducible.

## Mapa de esta documentación

| Documento | Qué explica |
|---|---|
| [modelo.md](modelo.md) | Tablas, relaciones, índices y las decisiones de diseño detrás de ellos |
| [seguridad.md](seguridad.md) | Quién puede leer y escribir cada tabla, y por qué |
| [storage.md](storage.md) | Buckets, rutas de archivos, firmas de URL y ciclo de vida de las imágenes |
| [migraciones.md](migraciones.md) | Qué hace cada archivo SQL y cómo aplicarlo a un proyecto |
| [configuracion.md](configuracion.md) | Ajustes del proyecto, claves, variables de entorno y opciones de Auth |
| [integracion-backend.md](integracion-backend.md) | Cómo se conecta el backend a la base, a Auth y a Storage |

## Quién usa Supabase y con qué

```mermaid
flowchart LR
  App[App móvil] -->|clave pública + token del usuario| SB[(Supabase)]
  BE[Backend] -->|clave secreta y usuario postgres| SB
  BE -->|imágenes y parámetros| GPU[Servicio de GPU]
```

- **La app móvil** consulta Supabase directamente con la clave pública y el token de la sesión.
  Las políticas de seguridad por fila (RLS) limitan lo que cada usuario ve.
- **El backend** ([docs/backend/](../backend/README.md)) usa la clave secreta para Storage y
  una conexión PostgreSQL con el usuario `postgres`. Él comprueba la propiedad de cada dato
  antes de modificarlo.
- **El servicio de GPU** no accede a Supabase. El backend le envía las imágenes y guarda sus
  respuestas.

## Estructura del directorio

```
infra/supabase/
├── .env.example      plantilla de variables, sin valores reales
├── .gitignore        excluye .env del control de versiones
└── migrations/       SQL versionado; se aplica en orden
```

Los valores reales van en `infra/supabase/.env`, que git ignora. La plantilla
[`.env.example`](../../infra/supabase/.env.example) documenta cada variable.
