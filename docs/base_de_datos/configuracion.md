# Configuración del proyecto

Esta página describe el proyecto de Supabase: sus ajustes, sus claves y las variables que las
usan. Los valores reales nunca se escriben en el repositorio.

## Proyecto

| Opción | Valor | Motivo |
|---|---|---|
| Plan | Free | Suficiente para el alcance actual |
| Región | East US (North Virginia) | Menor latencia habitual desde Ecuador que São Paulo |
| Claves de API | `sb_publishable_…` y `sb_secret_…` | Son las claves vigentes. Las heredadas (`anon`, `service_role`) no se usan |
| Firma de tokens | ECC P-256 (ES256) | El backend valida los tokens con la clave pública, sin secreto compartido |
| Conexión a la base | Session pooler (IPv4) | La conexión directa solo funciona con IPv6 |

## Claves y variables

Las variables están en la plantilla [`.env.example`](../../infra/supabase/.env.example). Los
valores reales van en `infra/supabase/.env`, que git ignora.

| Variable | Qué es | Dónde se obtiene en el panel | App | Backend |
|---|---|---|---|---|
| `SUPABASE_URL` | URL del proyecto | *Project Settings → Data API* | Sí | Sí |
| `SUPABASE_PUBLISHABLE_KEY` | Clave pública; sirve a cualquiera, con RLS como límite | *Project Settings → API Keys* | Sí | Sí |
| `SUPABASE_SECRET_KEY` | Clave secreta; salta RLS | *Project Settings → API Keys → Secret keys* | No | Sí |
| `DB_R2DBC_URL` | Cadena de conexión R2DBC al session pooler | *Connect → Connection string → Session pooler* | No | Sí |
| `DB_USUARIO` | Usuario del pooler, con la forma `postgres.REF` | *Connect → Connection parameters* | No | Sí |
| `DB_CLAVE` | Contraseña de la base | Definida al crear el proyecto | No | Sí |
| `SUPABASE_JWT_ISSUER` | Emisor de los tokens: `https://REF.supabase.co/auth/v1` | Se forma con el identificador del proyecto | No | Sí |
| `SUPABASE_JWKS_URL` | Llaves públicas para validar tokens: `…/auth/v1/.well-known/jwks.json` | Se forma con el identificador del proyecto | No | Sí |

- `DB_R2DBC_URL` tiene esta forma: `r2dbc:postgresql://HOST:5432/postgres?sslMode=require`,
  donde `HOST` es el del session pooler.
- La app recibe `SUPABASE_URL` y `SUPABASE_PUBLISHABLE_KEY` al compilarse, con
  `--dart-define`; las lee en
  [`upsglam_movil/lib/config/entorno.dart`](../../upsglam_movil/lib/config/entorno.dart).
  La clave secreta y las credenciales de la base nunca llegan a la app.

## Autenticación

Estos ajustes están en el panel, en *Authentication → Sign In / Providers → Email*. Ninguna
migración los define.

| Opción | Valor |
|---|---|
| Allow new users to sign up | Activado |
| Allow anonymous sign-ins | Desactivado |
| Proveedores | Solo Email |
| Confirm email | Desactivado. El correo gratuito de Supabase solo envía a los miembros de la organización |
| Minimum password length | 8 |
| Password requirements | Minúsculas, mayúsculas, dígitos y símbolos |
| Prevent use of leaked passwords | Desactivado; solo está disponible en el plan Pro |
| Magic links y OTP por correo | Desactivado |

La política de contraseñas la aplica Supabase aunque falle la validación de la aplicación. La
validación de la app ([formularios](../frontend/reglas/06-formularios.md)) es una comodidad
para el usuario; la barrera real es la del servidor.

El token de sesión que usa la app lo emite Supabase Auth y lo valida el backend con las
llaves de `SUPABASE_JWKS_URL`. Cómo funciona esa validación se explica en
[integracion-backend.md](integracion-backend.md).
