# Modelo relacional

Todas las tablas están en el esquema `public` y se crean con la
[migración del esquema](../../infra/supabase/migrations/20261126120000_esquema.sql).
La tabla `auth.users` la gestiona Supabase Auth.

![Modelo relacional de UPSGlam](modelo-relacional.webp)

## Tablas

| Tabla | Qué guarda | Clave primaria |
|---|---|---|
| `perfiles` | Datos públicos de cada cuenta; una fila por usuario de Auth | `id` (igual al de `auth.users`) |
| `procesamientos` | Historial: una fila por solicitud enviada al servicio de GPU | `id` |
| `metricas_gpu` | Tiempos de la ejecución en GPU de un procesamiento | `procesamiento_id` |
| `kernels_lanzados` | Un registro por cada kernel lanzado, en su orden | `procesamiento_id` + `orden` |
| `publicaciones` | Imagen publicada, su texto y si es privada | `id` |
| `comentarios` | Comentarios de una publicación | `id` |
| `me_gusta` | Me gusta de un usuario a una publicación | `publicacion_id` + `usuario_id` |
| `seguidores` | Quién sigue a quién | `seguidor_id` + `seguido_id` |

```mermaid
erDiagram
  perfiles ||--o{ procesamientos : solicita
  procesamientos ||--o| metricas_gpu : tiene
  procesamientos ||--o{ kernels_lanzados : lanza
  procesamientos |o--o| publicaciones : "se publica como"
  perfiles ||--o{ publicaciones : escribe
  publicaciones ||--o{ comentarios : recibe
  publicaciones ||--o{ me_gusta : recibe
  perfiles ||--o{ comentarios : escribe
  perfiles ||--o{ me_gusta : da
  perfiles }o--o{ perfiles : sigue
```

El diagrama omite los atributos; la imagen de arriba los muestra todos.

## Valores permitidos

Las restricciones `CHECK` de la base rechazan datos fuera de estos rangos, sin importar qué
cliente los envíe.

| Campo | Restricción |
|---|---|
| `perfiles.usuario` | 3 a 20 caracteres: letras, dígitos, `.` y `_`. Único sin distinguir mayúsculas |
| `perfiles.nombre` | 3 a 60 caracteres después de quitar espacios sobrantes |
| `perfiles.descripcion` | Hasta 150 caracteres; vacía por defecto |
| `publicaciones.texto` | Hasta 500 caracteres; vacío por defecto |
| `comentarios.texto` | 1 a 300 caracteres después de quitar espacios |
| `procesamientos.filtro`, `publicaciones.filtro` | Uno de: `media`, `nitidez`, `laplaciano`, `sobel`, `relieve`, `ups`, `cromatica` |
| `kernels_lanzados.kernel` | Uno de: `convolucion_rgb`, `convolucion_gris`, `sobel`, `colorear_ups`, `cromatica` |

Los filtros y los kernels se guardan como restricciones y no como tablas, porque son un
catálogo pequeño y cerrado. Para saber qué kernels lanza cada filtro, véase
[servicio-gpu/filtros.md](../backend/servicio-gpu/filtros.md).

## Decisiones de diseño

### Estados de un procesamiento

Cada procesamiento empieza en `aplicando` y termina en `lista` o en `fallo`.

```mermaid
flowchart LR
  A[aplicando] --> L[lista]
  A --> F[fallo]
```

Las restricciones fijan qué campos debe tener cada estado:

| Estado | Exige | Prohíbe |
|---|---|---|
| `aplicando` | Nada | Fecha de fin (`terminado`) |
| `lista` | `resultado_clave` y `terminado` | |
| `fallo` | `error_codigo` y `terminado` | |

La base no controla el orden de las transiciones; esa parte la controla el backend.

### Historial completo

Se guarda cada solicitud enviada a la GPU, se publique o no. Así el historial del usuario
muestra también los intentos fallidos. El identificador que devuelve el servicio
(`gpu_solicitud_id`) es único y permite cruzar una fila con los registros del servicio. Queda
vacío solo cuando el servicio no llegó a responder o la solicitud falló antes de llamarlo.

### Métricas no disponibles

`metricas_gpu` tiene una fila solo si la solicitud llegó a lanzar kernels. Si falló antes, no
hay fila: no se guardan ceros que parezcan medidas reales.

### Un kernel por fila

`kernels_lanzados` guarda cada lanzamiento en su orden real. El filtro Laplaciano lanza dos
veces `convolucion_gris`, y UPS lanza `sobel` y después `colorear_ups`. Con una fila por
lanzamiento se puede consultar con SQL el tiempo de cada kernel según la resolución.

Los kernels usan una malla bidimensional, con un hilo por píxel, así que solo se guardan
`bloque_x`, `bloque_y`, `grid_x` y `grid_y`. Una restricción comprueba que
`hilos = bloque_x × bloque_y × grid_x × grid_y`, para que los tres valores no se contradigan.

### Tiempos fuera de la GPU

El desglose de tiempos del servicio se guarda en `tiempos_servicio` (JSON), porque su forma
puede cambiar sin necesidad de migrar la base. El tiempo que pasa fuera de la GPU se obtiene
por diferencia: `ms_total_api` − `ms_kernel` − copias. `ms_total_api` lo mide el backend de
punta a punta y se completa al terminar la solicitud, por eso puede ser nulo.

### Usuario y correo

`usuario` es único sin distinguir mayúsculas (`Paul` y `paul` son el mismo) y un trigger
impide cambiarlo. El correo no se copia a `perfiles`: vive en `auth.users` y el backend lo
devuelve solo en el perfil propio.

### Contadores calculados

Los me gusta, comentarios, seguidores y publicaciones se cuentan en cada consulta. No se
guardan como columnas, para que nunca se desincronicen.

### Paginación por cursor

Las listas se paginan por cursor, no por número de página. El cursor es la pareja
(fecha, id): dos filas pueden tener la misma fecha, y el id desempata. Los índices siguen
ese orden:

| Índice | Sirve para |
|---|---|
| `publicaciones_inicio_cursor` | Inicio: solo publicaciones públicas, de la más nueva a la más antigua (índice parcial, `WHERE NOT privada`) |
| `publicaciones_autor_cursor` | Cuadrícula de publicaciones de un perfil |
| `procesamientos_usuario_cursor` | Historial del usuario |
| `comentarios_publicacion_cursor` | Comentarios de una publicación, de más antiguos a más nuevos |
| `seguidores_seguido_cursor` | Lista de seguidores de una persona |
| `me_gusta_usuario`, `comentarios_autor` | Buscar las filas de un usuario, por ejemplo al borrar su cuenta |

### Eliminación en cascada

| Al borrar | Se borra también | Lo que queda |
|---|---|---|
| La cuenta (`auth.users`) | Su perfil y todo lo que creó | Nada |
| Un procesamiento | Sus métricas y kernels | Su publicación, si existe, con su imagen; pierde solo el enlace |
| Una publicación | Sus comentarios y me gusta | Nada |

Los archivos de Storage no se borran con estas cascadas; el backend los elimina aparte
([storage.md](storage.md)).

## Relación con el servicio de GPU

La respuesta de `POST /api/procesar` se guarda en las tablas así:

| Campo de la respuesta | Columna |
|---|---|
| `id` (igual a la cabecera `X-Request-Id`) | `procesamientos.gpu_solicitud_id` |
| `parametros`, `ancho`, `alto` | `procesamientos.parametros`, `ancho`, `alto` |
| `metricas.hilos_lanzados`, `ms_kernel`, `ms_cpu_gpu`, `ms_gpu_cpu` | Columnas homónimas de `metricas_gpu` |
| `tiempos_ms.total` | `metricas_gpu.ms_total_servicio` |
| `tiempos_ms` completo | `metricas_gpu.tiempos_servicio` |
| `metricas.kernels[i]` | Una fila de `kernels_lanzados`: `orden = i + 1`, `bloque[0..1]`, `grid[0..1]`, `hilos`, `ms` |
| Error: `error`, `detalle` | `procesamientos.error_codigo`, `error_detalle`, y `estado = fallo` |

La respuesta completa del servicio está en
[servicio-gpu/api.md](../backend/servicio-gpu/api.md).
