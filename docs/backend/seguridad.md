# Seguridad del backend

El backend no emite tokens ni guarda contraseñas. Supabase Auth registra a los usuarios e inicia su
sesión, y el backend solo valida los tokens de acceso que la aplicación le envía. Cada petición
protegida lleva la cabecera `Authorization: Bearer <token>`.

## Validación del token

La cadena de seguridad está en [SeguridadConfig.java](../../upsglam_backend/src/main/java/ups/psn/jcr/config/SeguridadConfig.java).
Cada token debe cumplir:

| Comprobación | Qué se valida |
|---|---|
| Firma | ES256 (curva P-256), con la llave pública del conjunto JWKS de Supabase (`upsglam.seguridad.jwks-url`) |
| Emisor (`iss`) | Igual a `upsglam.seguridad.emisor` |
| Vigencia | `exp` y `nbf` dentro de la fecha actual, con las validaciones por defecto de Spring |
| Audiencia (`aud`) | Contiene `authenticated` ([ValidadorAudiencia.java](../../upsglam_backend/src/main/java/ups/psn/jcr/config/ValidadorAudiencia.java)) |
| Usuario (`sub`) | Presente y no vacío; es el `id` del usuario en `auth.users` y en `perfiles` |

Las propiedades `emisor`, `jwks-url` y `audiencia` se declaran en
[SeguridadPropiedades.java](../../upsglam_backend/src/main/java/ups/psn/jcr/config/SeguridadPropiedades.java)
y se leen de `application.yaml` ([configuracion.md](configuracion.md)). Las llaves públicas se descargan
del JWKS y Spring las guarda en caché, así que no se consulta a Supabase en cada petición.

Un token ausente o que no supera alguna comprobación produce `401 no_autenticado`. Una operación que
el usuario autenticado no puede realizar produce `403 prohibido`. Ambas respuestas usan
`ProblemDetail` ([api.md](api.md)).

El backend no usa secretos compartidos para validar tokens ni las claves `anon` y `service_role`.
La configuración de Spring Security desactiva los formularios, el inicio de sesión HTTP básico, las
cookies de sesión y la protección CSRF, porque la API no usa cookies: cada petición se autentica solo
con su token.

## Rutas públicas

| Ruta | Motivo |
|---|---|
| `GET /api/salud` | Comprobación de estado de Docker Compose y de quien opera el servidor |
| `GET /api/usuarios/disponible` | Permite comprobar un nombre de usuario antes de registrarse, cuando aún no hay sesión |

Todas las demás rutas exigen un token válido.

## Propiedad de los datos

El backend se conecta a PostgreSQL con el usuario propietario de las tablas, así que las políticas de
seguridad por fila de Supabase no se aplican a sus consultas ([base de datos](../base_de_datos/supabase.md)).
Por eso la propiedad de los datos se controla en el propio backend:

- El identificador del usuario sale siempre del claim `sub` del token. Nunca se toma del cuerpo de la
  petición ni de la ruta. En rutas como `/api/usuarios/{id}`, ese `id` identifica el recurso que se
  consulta, no al usuario que actúa.
- Las consultas de recursos privados incluyen al propietario en la propia sentencia SQL. Una fila
  ajena se trata igual que una inexistente, con 404, de modo que la respuesta no revela si existe.

| Recurso | Lectura | Modificación y eliminación |
|---|---|---|
| Perfil | Cualquier usuario con sesión; el correo solo en el perfil propio | Solo el propio, con nombre, descripción y avatar |
| Procesamientos, métricas y fotos | Solo el propietario | Solo el propietario |
| Publicación pública | Cualquier usuario con sesión | Solo el autor |
| Publicación privada | Solo el autor | Solo el autor |
| Comentario | Quien puede ver la publicación | El autor del comentario o el autor de la publicación |
| Me gusta | Quien puede ver la publicación | Solo el propio usuario |
| Seguidores | El usuario seguido | Solo el seguidor |
| Eventos en tiempo real | Los de publicaciones públicas y los de las propias privadas | Solo lectura |

## Imágenes y Storage

- Solo el backend escribe, firma y elimina archivos en Supabase Storage. El cliente
  ([ClienteStorage.java](../../upsglam_backend/src/main/java/ups/psn/jcr/integracion/ClienteStorage.java))
  sube con `x-upsert: false`, de modo que un archivo existente no se sobrescribe.
- La ruta de cada archivo empieza por el `sub` del token, y ningún dato de la petición forma parte de
  ella. La ruta de la publicación o del procesamiento se construye en el servidor.
- El nombre del bucket y la ruta solo admiten letras, números, `.`, `_`, `-` y `/`, sin `..`. Así
  ningún dato puede cambiar la dirección de la petición a Storage.
- Las URL firmadas caducan a los 3600 s y se generan solo para archivos que el usuario puede ver. Los
  registros nunca contienen URL firmadas.
- Un error de Storage se responde como `502 storage_no_disponible`. El cuerpo de la respuesta de
  Supabase no se lee ni se devuelve, así que ni la respuesta ni los registros contienen la clave.
- Al cambiar el avatar, el archivo anterior solo se elimina si su URL pertenece al bucket de avatares
  y a la carpeta del propio usuario.

## Secretos

| Secreto | Dónde se usa |
|---|---|
| `SUPABASE_SECRET_KEY` | Solo `integracion/ClienteStorage`, en la cabecera `apikey`. Nunca como token de portador |
| `DB_CLAVE` | Solo la conexión R2DBC |
| `SUPABASE_JWT_ISSUER`, `SUPABASE_JWKS_URL` | Validación de tokens. Son valores públicos de configuración |

Los secretos se leen de variables de entorno, y ningún archivo del repositorio los contiene. El archivo
`infra/supabase/.env` está en `.gitignore`, y la plantilla `infra/supabase/.env.example` solo tiene
marcadores. La clave secreta no aparece en respuestas, registros ni mensajes de error.

La aplicación móvil recibe solo `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` y `API_URL`, en tiempo de
compilación ([configuracion.md](configuracion.md#aplicación-móvil)). La clave publicable está pensada
para el cliente; la secreta no sale del backend.

## Lo que no está implementado

- **Autenticación entre el backend y el servicio de GPU.** No existe. En el despliegue actual, el
  servicio de GPU publica su puerto solo en `127.0.0.1` del servidor, y solo el backend llega a él
  por la red de Compose.
- **HTTPS en el backend.** No está configurado. El backend escucha en HTTP por el puerto 8080 en la
  red local; un despliegue público necesitaría un proxy con TLS delante.
