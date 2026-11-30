# Seguridad del backend

**Estado:** parcialmente implementado. La validación del token, la cadena de seguridad, las
rutas públicas `GET /salud` y `GET /usuarios/disponible` y el formato de los errores 401 y 403
están implementados. De las reglas de propiedad de los datos (sección 3) están implementadas las
de perfiles, las de procesamientos (creación, historial, detalle, métricas y eliminación), las
de publicaciones (creación, Inicio, lista por usuario, detalle, edición y eliminación) y las de
me gusta y comentarios, las de seguidores y las de los eventos en tiempo real. Del acceso
a Storage (sección 4) están implementados el cliente, el cambio de avatar y las URL firmadas de
`POST /procesamientos`, `GET /historial`, `GET /procesamientos/{id}` y de las rutas de
publicaciones.

## 1. Validación del token

El backend es un servidor de recursos OAuth2: no emite tokens ni gestiona contraseñas. La
aplicación obtiene el token de acceso de Supabase Auth y lo envía en
`Authorization: Bearer <token>`.

| Comprobación | Valor |
|---|---|
| Algoritmo de firma | ES256 (ECC P-256), con la llave pública de `SUPABASE_JWKS_URL` |
| Emisor (`iss`) | `SUPABASE_JWT_ISSUER` |
| Audiencia (`aud`) | `authenticated` |
| Vigencia (`exp`) | Vigente en el momento de la petición |
| Usuario | Claim `sub`, el `id` de `auth.users` y de `perfiles` |

- Spring Security descarga y guarda en caché las llaves públicas, por lo que no se consulta
  Supabase en cada petición.
- Un token ausente o que no supera alguna comprobación produce 401 `no_autenticado` en
  formato `ProblemDetail` ([api.md §3](api.md)).
- La validación está en `config/SeguridadConfig` (cadena `SecurityWebFilterChain` y decodificador
  ES256) y en `config/ValidadorAudiencia` (audiencia y presencia del claim `sub`).
- No se usa un secreto compartido ni las claves heredadas `anon` y `service_role`.

## 2. Rutas públicas

| Ruta | Motivo |
|---|---|
| `GET /api/salud` | Comprobación de salud de Docker Compose |
| `GET /api/usuarios/disponible` | Se consulta antes del registro, cuando aún no hay sesión |

Toda otra ruta exige un token válido. La interfaz no habilita sesiones, formularios de inicio
de sesión ni protección CSRF, porque la API no usa cookies.

## 3. Propiedad de los datos

El backend se conecta a PostgreSQL como `postgres`, propietario de las tablas, por lo que las
políticas RLS no se le aplican ([supabase.md §4](../base_de_datos/supabase.md)). Esta capa es,
por tanto, obligatoria:

- Toda lectura de un recurso privado incluye en la consulta la condición del propietario
  (`usuario_id = :sub`, `autor_id = :sub` o `not privada or autor_id = :sub`). No basta con
  leer la fila y comprobar después.
- Toda modificación o eliminación incluye en la sentencia la condición del propietario. Si no
  se afecta ninguna fila, se responde 404 o 403 según [api.md §3](api.md), sin alterar datos.
- El identificador del usuario se toma siempre del token, nunca del cuerpo ni de la ruta. En
  las rutas con `{id}` de usuario, ese `id` identifica el recurso consultado y no al usuario
  que actúa.

| Recurso | Lectura | Modificación y eliminación |
|---|---|---|
| Perfil | Cualquier usuario con sesión; `correo` solo en el propio | Solo el propio, y solo `nombre`, `descripcion` y avatar |
| Procesamientos y métricas | Solo el propietario | Solo el propietario |
| Publicación pública | Cualquier usuario con sesión | Solo el autor |
| Publicación privada | Solo el autor | Solo el autor |
| Comentario | Quien puede ver la publicación | Elimina el autor del comentario o de la publicación |
| Me gusta | Quien puede ver la publicación | Solo el propio |
| Seguidores | Solo el usuario seguido | Solo el seguidor |
| Eventos en tiempo real | Los de publicaciones públicas y los de las propias privadas; el filtro se aplica en el backend con la visibilidad del evento | — |

## 4. Imágenes

- Solo el backend escribe y elimina en Storage, con `SUPABASE_SECRET_KEY` y la cabecera
  `x-upsert: false`, de modo que ningún archivo existente puede sobrescribirse.
- Las rutas de los archivos se construyen en el backend con el `sub` del token como primera
  carpeta; ningún dato de la petición interviene en la ruta.
- Las URL firmadas se generan solo para archivos que el usuario puede ver y caducan en una
  hora. El cliente de Storage las genera (`expiresIn: 3600`); las entregan `POST /procesamientos`,
  `GET /historial`, `GET /historial/fotos`, `GET /procesamientos/{id}` y
  `GET /procesamientos/{id}/foto`, para el original y el resultado de procesamientos
  del propio usuario, y las rutas de publicaciones, para la imagen de las publicaciones que el
  usuario puede ver (las públicas y las propias). Los registros no las contienen.
- Un procesamiento solo se crea y se modifica con el `sub` del token: toda modificación de su
  fila (paso a `lista` o a `fallo`) incluye al propietario y el estado `aplicando` en la
  condición. Su lectura (historial, historial por foto, detalle, foto con la ficha técnica de GPU de cada
  procesamiento y métricas con sus kernels) y su eliminación incluyen
  también al propietario en la consulta, de modo que un procesamiento ajeno es indistinguible de
  uno inexistente (404). La eliminación incluye además que el estado no sea `aplicando`, en la
  misma sentencia que borra la fila.
- Una publicación se lee con la condición de visibilidad (`not privada or autor_id = :sub`) dentro
  de la propia consulta, y se edita o elimina con `autor_id = :sub` en la sentencia, de modo que
  una publicación privada ajena es indistinguible de una inexistente (404). Si la sentencia no
  afecta ninguna fila, una segunda consulta con la misma condición de visibilidad decide entre 403
  (pública ajena) y 404. Los contadores del perfil cuentan las publicaciones privadas solo en el
  perfil propio. Al eliminar una publicación, el archivo del resultado solo se elimina si está en
  la carpeta del propio autor.
- Los me gusta y los comentarios se modifican con una sola sentencia que incluye la condición de
  visibilidad de la publicación (`not privada or autor_id = :sub`) y el `sub` del token como
  usuario del me gusta o autor del comentario. Un comentario se elimina solo si el `sub` es el
  autor del comentario o de la publicación y la publicación es visible para él; la misma
  sentencia informa si el comentario era visible y si estaba autorizado, de modo que se distingue
  404 (inexistente o no visible) de 403 (visible pero ajeno) sin leer antes la fila.
- La clave secreta viaja únicamente en la cabecera `apikey`, nunca como token de portador, y
  solo la lee `integracion/ClienteStorage`. Los errores de Storage se traducen a 502
  `storage_no_disponible` sin leer ni propagar su cuerpo, de modo que la respuesta y los
  registros no contienen la clave.
- El nombre del bucket y la ruta de cada operación se validan en el cliente (solo letras,
  números, `.`, `_`, `-` y `/`, sin `..`), de modo que ningún dato altere la dirección de la
  petición.
- Al cambiar el avatar solo se elimina el archivo anterior si su URL pertenece al bucket
  `avatares` del proyecto y a la carpeta del propio usuario.

## 5. Secretos

- `SUPABASE_SECRET_KEY`, `DB_CLAVE` y el resto de las credenciales se leen de variables de
  entorno ([configuracion.md](configuracion.md)) y nunca se escriben en el repositorio.
- La clave secreta solo se usa en el paquete `integracion/`. No aparece en respuestas,
  registros ni mensajes de error.
- La aplicación móvil solo contiene `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` y `API_URL`.

## 6. Fuera del alcance actual

- **Pendiente de definición:** la autenticación entre el backend y el servicio de GPU. En el
  despliegue actual el servicio de GPU publica su puerto solo en `127.0.0.1` del servidor, para
  diagnóstico local; desde la red solo es accesible el backend.
- **No implementado:** HTTPS en el backend. En la demostración por red local se usa HTTP; un
  despliegue público requeriría un proxy con TLS.
