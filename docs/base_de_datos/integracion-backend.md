# Integración con el backend

El backend ([upsglam_backend](../../upsglam_backend/)) usa tres partes de Supabase: la base de
datos por R2DBC, la validación de tokens de Auth y la API REST de Storage. Este documento
resume cómo se conecta a cada una. La configuración completa está en
[`application.yaml`](../../upsglam_backend/src/main/resources/application.yaml).

## Base de datos (R2DBC)

```yaml
spring:
  r2dbc:
    url: ${DB_R2DBC_URL}
    username: ${DB_USUARIO}
    password: ${DB_CLAVE}
    pool:
      initial-size: 1
      max-size: ${DB_POOL_MAX:10}
```

- El backend entra como `postgres`, dueño de las tablas. Por eso RLS no se le aplica (ver
  [seguridad.md](seguridad.md)).
- El session pooler reserva una conexión de PostgreSQL por cada conexión del pool. El tamaño
  máximo del pool (`max-size`) debe quedarse por debajo del límite de conexiones del plan y
  dejar margen para otros clientes.

## Validación de tokens

El backend valida el token que envía la app en cada petición. Las propiedades son propias del
backend, bajo el prefijo `upsglam.seguridad`:

```yaml
upsglam:
  seguridad:
    emisor: ${SUPABASE_JWT_ISSUER}
    jwks-url: ${SUPABASE_JWKS_URL}
    audiencia: authenticated
```

- El token se valida con las llaves públicas de `SUPABASE_JWKS_URL`. No hay un secreto
  compartido que guardar.
- El identificador del usuario es el claim `sub`. La audiencia esperada es `authenticated`.
- Las rutas públicas del backend (por ejemplo `GET /api/usuarios/disponible`) no exigen token.

## Storage (API REST)

El backend habla con Storage por HTTP con la clave secreta en la cabecera `apikey`. Todas las
rutas empiezan por `{SUPABASE_URL}/storage/v1`.

| Operación | Petición |
|---|---|
| Subida | `POST /object/{bucket}/{ruta}` con `x-upsert: false` |
| URL firmada | `POST /object/sign/{bucket}/{ruta}` con `{"expiresIn": 3600}` |
| Eliminación | `DELETE /object/{bucket}` con `{"prefixes": [rutas]}` |
| URL pública (avatares) | `GET /object/public/avatares/{ruta}` |

El formato de las rutas y los buckets está en [storage.md](storage.md).

## Qué comprueba el backend

- Toda modificación o borrado filtra por el dueño del token. Si no coincide, responde 403 o 404
  sin cambiar datos.
- El correo de un usuario se lee de `auth.users`, nunca de `perfiles`.
- Las respuestas a la app incluyen `imagenUrl`, una URL firmada, e `imagenClave`, la ruta del
  archivo.
- La lista de seguidores y el número de seguidores se calculan en el backend, no en la app.

## Tiempo real

Los me gusta y los comentarios nuevos llegan a la app por SSE desde el backend. Supabase
Realtime no se usa.
