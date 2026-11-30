# Seguridad

## Modelo

El backend es un servidor de recursos OAuth 2.0 sin estado. Supabase Auth registra a las
personas, inicia sus sesiones y emite los tokens; el backend solo los valida. No emite
tokens, no guarda contraseñas, no usa cookies ni sesiones de servidor, y tiene desactivados
CSRF, el formulario de inicio de sesión y HTTP Basic, que no tienen sentido con un token en
la cabecera `Authorization`.

La protección se aplica en dos capas: el backend (autenticación y propiedad de los datos) y
las políticas RLS de la base de datos, que protegen el acceso directo con la clave pública.
El backend se conecta con el rol propietario de las tablas, al que RLS no se aplica, por lo
que su propio control es obligatorio. El detalle de las políticas está en
[Base de datos y Supabase](../../docs/base_de_datos/supabase.md).

## Validación del token

Cada petición debe llevar `Authorization: Bearer <token>`. El token se acepta solo si cumple
todo lo siguiente:

| Comprobación | Detalle |
|---|---|
| Algoritmo | Solo ES256. Cualquier otro se rechaza |
| Firma | Se verifica con las claves públicas del conjunto JWKS de Supabase (`SUPABASE_JWKS_URL`), que se obtienen y se guardan en caché; no hay secreto compartido |
| Emisor | El claim `iss` debe ser `SUPABASE_JWT_ISSUER` |
| Vigencia | El token no puede estar vencido ni usarse antes de tiempo, con la tolerancia de reloj predeterminada de Spring Security (60 segundos) |
| Audiencia | El claim `aud` debe incluir `authenticated` |
| Usuario | El claim `sub` debe existir y no estar vacío |

El usuario de cada operación es el claim `sub`. Ningún controlador lo toma del cuerpo, de la
ruta ni de un parámetro.

## Rutas públicas

Solo dos rutas se atienden sin token, ambas por `GET`:

| Ruta | Motivo |
|---|---|
| `/api/salud` | Comprobación de salud de Docker y del equipo |
| `/api/usuarios/disponible` | La app la consulta antes del registro, cuando aún no hay sesión |

Cualquier otra ruta, método o ruta inexistente exige un token válido.

Sin token, o con un token inválido o vencido, se responde `401 no_autenticado`; si una
operación no está permitida para el usuario autenticado, `403 prohibido`. Ambas son
respuestas `ProblemDetail`, igual que el resto de los errores (ver [api.md](api.md#errores)).

## Propiedad de los datos

Las consultas que leen datos privados y las que modifican datos incluyen al propietario o la
visibilidad en la propia sentencia SQL; no se lee primero y se comprueba después. El resultado es el siguiente:

| Recurso | Regla |
|---|---|
| Procesamientos, métricas e historial | Solo su propietario. Uno ajeno es indistinguible de uno inexistente: `404` |
| Publicaciones públicas | Las ve cualquier usuario autenticado; solo su autor las modifica o elimina (`403` para otro usuario) |
| Publicaciones privadas | Solo su autor. Para otro usuario no existen: `404` en la lectura, en la edición y en cualquier operación asociada (me gusta, comentarios); sus eventos solo se entregan a su autor |
| Comentarios | Los ve quien ve la publicación. Los elimina su autor o el autor de la publicación |
| Me gusta | Cada usuario da y quita el suyo |
| Seguidores | La lista de seguidores solo la consulta su dueño (`403` para otra cuenta). Cada usuario sigue y deja de seguir con su propia cuenta |
| Perfil | Cualquier usuario autenticado ve un perfil; el correo solo aparece en el propio. Solo se editan el nombre, la descripción y el avatar; el nombre de usuario no cambia nunca |

Responder `404` y no `403` ante lo privado evita revelar que el recurso existe.

## Validación de la entrada

- El formato de una imagen se determina por los primeros bytes del archivo (JPEG, PNG o
  WEBP), nunca por la extensión ni por el tipo que declara el cliente. Los tamaños máximos
  son 25 MB para fotos y 2 MB para avatares.
- Las imágenes se leen en memoria, con el límite de tamaño, y ninguna parte se escribe en el
  disco del servidor.
- Los textos se recortan y se comprueban contra la longitud máxima; los identificadores deben
  ser UUID; el filtro y sus parámetros se validan contra el catálogo antes de llamar a la GPU.
- Un campo JSON con un tipo equivocado se rechaza y no se convierte en silencio.
- El cursor de paginación es un texto opaco que se decodifica y valida; uno inválido produce
  `422`.
- Los valores recibidos se enlazan como parámetros de las consultas SQL; ninguna los concatena.

## Imágenes y URL firmadas

| Bucket | Acceso | Contenido |
|---|---|---|
| `originales` | Privado | Fotos tal como se enviaron |
| `resultados` | Privado | Fotos con filtro; también la imagen de una publicación |
| `avatares` | Público | Fotos de perfil, con un nombre nuevo en cada cambio |

- Los archivos de `originales` y `resultados` se entregan con una URL firmada que genera el
  backend en cada consulta y vence a la hora. La base de datos guarda la ruta del archivo, no
  la URL firmada.
- Las rutas de los archivos que crea el backend empiezan por la carpeta del usuario dueño
  (`{usuario}/...`), formada con el `sub` del token. Antes de cualquier operación, el cliente
  de Storage comprueba que bucket y ruta contengan solo caracteres seguros, que la ruta no
  contenga `..` y que no empiece por `/`.
- Solo el backend escribe en Storage. Sube con `x-upsert: false`, de modo que nunca
  sobrescribe un archivo.
- Al eliminar, la comprobación de la carpeta propia depende de la operación:
  - Al cambiar el avatar, solo se elimina el archivo anterior si su ruta está en la carpeta
    del usuario, aunque la URL guardada en la base indique otra cosa.
  - Al eliminar una publicación, solo se elimina su imagen si la ruta está en la carpeta del
    autor.
  - Al eliminar un procesamiento, se eliminan las claves de original y de resultado guardadas
    en su fila, sin una comprobación adicional de carpeta; esas claves las construye el
    propio backend con el usuario del token, y solo se alcanzan tras comprobar que la fila es
    del usuario.
- Con la clave pública, un usuario no puede subir, sobrescribir ni eliminar archivos.

## Secretos

- Las credenciales se leen de variables de entorno (ver [despliegue.md](despliegue.md#variables-de-entorno));
  el repositorio solo contiene la plantilla `infra/supabase/.env.example`, sin valores.
  `.env` está excluido de git y de la imagen de Docker.
- La clave secreta de Supabase (`SUPABASE_SECRET_KEY`) solo se usa en `ClienteStorage`, que
  la envía en la cabecera `apikey`. No se escribe en respuestas, registros ni mensajes de
  error. La aplicación móvil no la recibe.
- Las respuestas de error de Supabase Storage y del servicio de GPU no se propagan a la app:
  el backend las traduce a su propio `codigo` y detalle.
- La configuración del servidor desactiva los mensajes, las trazas y los detalles de
  validación en las respuestas de error. Una falla inesperada responde `500 error_interno`
  sin información interna, y la traza solo se registra en el servidor.
- Los registros incluyen, por cada procesamiento, una línea con los identificadores, el
  usuario, el filtro, el estado y el tiempo. No contienen tokens, claves ni URL firmadas.
- El contenedor se ejecuta con un usuario sin privilegios y la imagen contiene solo el JRE y
  el JAR.

## Limitaciones conocidas

- **Sin HTTPS.** El backend atiende por HTTP. En la red local, el token viaja sin cifrar entre
  la app y el backend. La compilación de publicación de la app solo permite `http` hacia el
  host de `API_URL`; todo lo demás, incluido Supabase, usa HTTPS. Un despliegue fuera de la
  red local requiere un proxy inverso con TLS delante del backend.
- **Servicio de GPU sin autenticación.** El backend se comunica con el servicio de GPU por
  HTTP y sin credenciales. En Docker Compose lo hace por la red interna, y el puerto del
  servicio se publica solo en `127.0.0.1`. El servicio no debe ser alcanzable desde otras
  máquinas.
- **Sin limitación de frecuencia.** El backend no limita las peticiones por usuario. La
  protección frente a la saturación del procesamiento es la cola del servicio de GPU, que
  responde `429 cola_llena` cuando está llena.
- **Tokens sin revocación inmediata.** El backend no consulta a Supabase Auth en cada
  petición: un token firmado y vigente se acepta hasta que vence, aunque la sesión se cierre.
- **Eventos en una sola instancia.** La difusión SSE vive en la memoria del proceso; con
  varias instancias, cada una solo entregaría los eventos de sus propias operaciones.
- **CORS.** No se configura, porque el único cliente es la aplicación móvil.
