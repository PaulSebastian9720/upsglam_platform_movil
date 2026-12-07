# Seguridad

El contenido público se puede leer; cada usuario modifica solo lo suyo; lo privado solo lo
ve su dueño. La protección tiene dos capas, y ninguna basta por sí sola.

| Capa | Quién entra | Cómo se controla |
|---|---|---|
| Base de datos (RLS) | La app móvil, con la clave pública y el token del usuario | Políticas por fila de PostgreSQL |
| Backend | El backend, con el usuario `postgres` y la clave secreta | Su propio código comprueba la propiedad de cada dato |

## Capa 1: políticas RLS

Todas las tablas tienen RLS activado. Una tabla con RLS niega cualquier acción para la que
no exista una política, así que, si una operación no aparece en la tabla de abajo, no está
permitida.

Sin sesión (rol `anon`) no se lee ninguna tabla: todas las políticas se aplican al rol
`authenticated`.

| Tabla | Acción | Quién | Condición |
|---|---|---|---|
| `perfiles` | Leer | Cualquier sesión | Sin restricción: los perfiles son públicos |
| `perfiles` | Editar | Su dueño | Solo su propia fila |
| `perfiles` | Crear / borrar | Nadie desde la API | Lo crea el trigger de registro; lo borra la cascada de la cuenta |
| `procesamientos` | Leer | Su dueño | `usuario_id` es el usuario del token |
| `metricas_gpu`, `kernels_lanzados` | Leer | Dueño del procesamiento | Función `procesamiento_propio` |
| `publicaciones` | Leer | Todos con sesión | Públicas, o privadas si el autor es quien pregunta |
| `publicaciones` | Crear, editar, borrar | El autor | `autor_id` es el usuario del token |
| `comentarios` | Leer y crear | Con sesión | Solo en publicaciones visibles; al crear, el autor es quien pregunta |
| `comentarios` | Borrar | Autor del comentario o autor de la publicación | No hay edición |
| `me_gusta` | Leer y dar | Con sesión | Solo en publicaciones visibles; al dar, el usuario es quien pregunta |
| `me_gusta` | Quitar | Quien lo dio | `usuario_id` es el usuario del token |
| `seguidores` | Leer | Las dos personas de la relación | Filas donde aparece quien pregunta |
| `seguidores` | Seguir / dejar de seguir | Seguidor | `seguidor_id` es el usuario del token |

Consecuencias prácticas:

- La lista de seguidores de una persona solo la ve ella misma. El número de seguidores y el
  indicador "lo sigo" de otros perfiles los calcula el backend, que sí puede verlos.
- Las métricas y los kernels solo los ve el dueño del procesamiento. Son datos de rendimiento
  y no forman parte del perfil público.
- Nadie puede editar un comentario ni cambiar el usuario de una cuenta.

### Funciones auxiliares

Dos funciones responden si una publicación o un procesamiento es visible para quien pregunta:

- `publicacion_visible(id)`: verdadero si la publicación es pública o si su autor es quien
  pregunta.
- `procesamiento_propio(id)`: verdadero si el procesamiento es del usuario del token.

Se declaran `SECURITY DEFINER`: se ejecutan con los permisos de su dueño, no con los de quien
llama. Así pueden consultar la tabla sin que se apliquen de nuevo las políticas de esa tabla, y
las políticas de comentarios y me gusta reutilizan la misma condición de visibilidad. Además,
`search_path` vacío y nombres completos (`public.publicaciones`) impiden que alguien
sustituya una tabla por otra en el camino de búsqueda. Solo el rol `authenticated` puede
ejecutarlas.

`(select auth.uid())` aparece en todas las políticas en lugar de `auth.uid()` directamente.
Así PostgreSQL calcula el usuario una vez por consulta y no una vez por fila.

## Triggers de seguridad

| Trigger | Cuándo | Qué hace |
|---|---|---|
| `perfiles_usuario_inmutable` | Antes de actualizar `usuario` | Rechaza cualquier cambio, venga de la app o del backend |
| `al_registrarse_crear_perfil` | Después de insertar en `auth.users` | Crea la fila de `perfiles` con los metadatos del registro |
| `perfiles_actualizado`, `publicaciones_actualizada` | Antes de actualizar | Ponen la fecha de modificación al día |

### Registro

La app envía `nombre` y `usuario` en los metadatos de `signUp`. El trigger de registro crea el
perfil dentro de la misma transacción que la cuenta, así que si falla, la cuenta no se crea y
no queda un usuario sin perfil. Los fallos posibles son:

- Falta un dato o no cumple su restricción de longitud o formato: error `23502` o `23514`.
- El usuario ya existe: violación de `perfiles_usuario_unico` (`23505`).

Supabase Auth devuelve estos errores como fallos genéricos. Por eso el backend ofrece antes
`GET /api/usuarios/disponible?usuario=…` para avisar al usuario antes de intentar el registro.

## Capa 2: el backend

El backend se conecta con el usuario `postgres`, que es el dueño de las tablas. El dueño de
una tabla no está sujeto a RLS, así que el backend no recibe ninguna protección de esa capa.
Por eso su código hace las mismas comprobaciones:

- Toda modificación o borrado incluye la condición de que el dueño sea el usuario del token.
  Si no lo es, responde 403 o 404 sin cambiar datos.
- Solo el backend escribe en `procesamientos`, `metricas_gpu` y `kernels_lanzados`.
- El backend valida el token de cada petición (ver
  [integracion-backend.md](integracion-backend.md)).

La documentación de la seguridad del backend está en
[docs/backend/seguridad.md](../backend/seguridad.md).
