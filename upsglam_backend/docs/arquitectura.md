# Arquitectura

## Visión general

El backend es una aplicación Spring Boot sobre Spring WebFlux. Las operaciones
de entrada y salida devuelven `Mono` o `Flux` y no bloquean hilos: el acceso a PostgreSQL usa R2DBC, las
llamadas a Supabase Storage y al servicio de GPU usan `WebClient`, y las imágenes se reciben
y se envían en memoria, sin archivos temporales en disco.

```mermaid
flowchart TB
    App["Aplicación móvil"]

    subgraph Backend["Backend (Spring WebFlux)"]
        Seg["Seguridad<br/>validación del JWT"]
        Ctl["Controladores"]
        Srv["Servicios"]
        Rep["Repositorios<br/>(DatabaseClient)"]
        Evt["Emisor de eventos SSE<br/>(en memoria)"]
        CS["ClienteStorage"]
        CG["ClienteGpu"]
        Err["Manejador de errores<br/>(ProblemDetail)"]
    end

    DB[("PostgreSQL<br/>Supabase")]
    St["Supabase Storage"]
    JW["Supabase Auth<br/>(JWKS)"]
    GPU["Servicio de GPU"]

    App -->|"HTTP + Bearer"| Seg --> Ctl --> Srv
    Srv --> Rep --> DB
    Srv --> CS --> St
    Srv --> CG --> GPU
    Srv -->|"cambios confirmados"| Evt -->|"GET /eventos"| App
    Seg -.->|"claves públicas"| JW
    Ctl -.-> Err
```

| Componente | Responsabilidad |
|---|---|
| Seguridad | Exige un token válido en cada ruta, salvo dos públicas; extrae al usuario del claim `sub` |
| Controladores | Definen las rutas, leen la petición y delegan en el servicio; no tienen lógica de negocio |
| Servicios | Aplican las reglas, validan los datos, coordinan repositorios y clientes |
| Repositorios | Ejecutan SQL con parámetros enlazados; las consultas de datos privados incluyen al propietario o la visibilidad |
| Clientes de integración | Traducen las respuestas y fallas de Storage y del servicio de GPU a errores de la API |
| Emisor de eventos | Reparte los cambios de me gusta y comentarios y las publicaciones nuevas a las conexiones SSE abiertas |
| Manejador de errores | Convierte cualquier excepción en una respuesta `ProblemDetail` con `codigo` |

## Módulos y capas

Cada recurso es un paquete de `ups.psn.jcr` con las mismas capas:

```
<recurso>/
├── <Recurso>Controller    rutas HTTP y validación de la forma de la petición
├── <Recurso>Service       reglas de negocio y propiedad de los datos
├── <Recurso>Repository    consultas SQL con DatabaseClient
└── dto/                   records de entrada y de salida
```

| Paquete | Contenido |
|---|---|
| `config` | Cadena de seguridad, decodificador JWT, `WebClient` de Storage y de GPU, catálogo de filtros y ajustes de Jackson. Las propiedades son `record` con `@ConfigurationProperties` |
| `comun` | `ErrorApi` y `ManejadorErrores`, `Paginacion`, `Cursor` y `Pagina`, `Subidas` (lectura de `multipart` en flujo), `FormatoImagen` (detección por firma del archivo) e `Identificadores` |
| `perfiles` | Perfil propio y ajeno, edición, avatar y disponibilidad de un nombre de usuario |
| `procesamientos` | Catálogo de filtros, aplicación de un filtro e historial (por procesamiento y agrupado por foto) |
| `publicaciones` | Publicar un procesamiento, Inicio, publicaciones de un usuario, edición y eliminación |
| `social` | Me gusta, comentarios, seguir y dejar de seguir |
| `eventos` | Difusión en tiempo real por SSE |
| `salud` | Estado de la base de datos y del servicio de GPU |
| `integracion` | `ClienteStorage` (único lugar donde se usa la clave secreta) y `ClienteGpu` |

Convenciones comunes:

- Los DTO son `record`. Nunca se devuelve una fila de la base directamente.
- Los parámetros de consulta de las listas se reciben como texto y se validan en el servicio,
  de modo que un valor inválido produce `422 campo_invalido` y no un error de conversión.
- El pool de conexiones es pequeño (máximo 5), porque el pooler de sesión de Supabase reserva
  una conexión de PostgreSQL por cada una del pool.
- Cada llamada a Storage y al servicio de GPU tiene un tiempo máximo explícito (ver [despliegue.md](despliegue.md)).

## Recorrido de aplicar un filtro

`POST /procesamientos` es el flujo más largo: coordina la base de datos, Storage y la GPU.

```mermaid
sequenceDiagram
    autonumber
    participant A as App
    participant B as Backend
    participant D as PostgreSQL
    participant S as Supabase Storage
    participant G as Servicio de GPU

    A->>B: POST /api/procesamientos (imagen, filtro, parámetros)
    B->>B: Valida tamaño, formato (por firma) y parámetros
    B->>D: INSERT procesamiento en estado "aplicando"
    B->>S: Sube el original (bucket originales)
    B->>G: POST /api/procesar
    G-->>B: id, parámetros aplicados y métricas
    B->>G: GET /api/resultados/{id}
    G-->>B: JPEG procesado
    B->>S: Sube el resultado (bucket resultados)
    B->>S: Firma las URL del original y del resultado
    B->>D: Una transacción: estado "lista", kernels y métricas
    B-->>A: 201 con el procesamiento
```

1. **Validación.** Antes de registrar nada, el backend comprueba que la imagen no supere
   25 MB, que sea JPEG, PNG o WEBP según sus primeros bytes y que el filtro y sus
   parámetros cumplan el catálogo. Una entrada inválida se rechaza sin dejar rastro.
2. **Registro.** Inserta la fila en estado `aplicando` con la ruta del original
   (`originales/{usuario}/{id}.{ext}`). El registro se completa aunque la app cancele la
   petición.
3. **Original.** Lo sube a Storage sin sobrescribir ningún archivo.
4. **GPU.** Envía la imagen al servicio con `multipart/form-data`, con el tiempo máximo de
   `upsglam.gpu.tiempo-procesar`, que incluye la espera en la cola del servicio. Comprueba
   que la respuesta traiga las métricas completas y al menos un kernel de dos dimensiones.
5. **Resultado.** Descarga el JPEG antes de que el servicio lo elimine, comprueba que lo sea
   y lo sube al bucket `resultados` (`resultados/{usuario}/{id}.jpg`).
6. **Cierre.** En una sola transacción pasa la fila a `lista`, inserta un registro por cada
   kernel lanzado y las métricas, con `ms_total_api` medido desde que llegó la petición. Si
   un paso falla, no queda nada de los anteriores.
7. **Respuesta.** Devuelve `201` con las URL firmadas del original y del resultado.

Estados del procesamiento:

| Estado | Significado |
|---|---|
| `aplicando` | La solicitud está en curso |
| `lista` | Terminó; tiene resultado, métricas y kernels |
| `fallo` | Terminó con error; conserva el código del error y el original, sin resultado ni métricas |

Si algo falla desde el registro (GPU saturada, Storage caído, tiempo agotado, la app cierra
la conexión), el procesamiento queda en `fallo` con el código del error, se elimina el
resultado si ya se había subido y la respuesta de error incluye el campo `procesamientoId`
para localizar el intento en el historial. Ningún intento fallido se presenta como exitoso.

**Varios filtros sobre la misma foto.** Los procesamientos de una misma foto comparten el
archivo original. Con la parte `originalDe` en lugar de `imagen`, el backend reutiliza el
original de un procesamiento propio: lo descarga de Storage sin volver a subirlo. Si ya
existe un procesamiento terminado con el mismo filtro y los mismos parámetros, lo devuelve
(`200`) sin llamar a la GPU. Si una solicitud idéntica sigue en curso, responde
`409 procesamiento_en_curso`. Esa decisión se toma dentro de una transacción con un
bloqueo por foto, de modo que dos solicitudes simultáneas no crean filas duplicadas. El
original se elimina junto con el último procesamiento que lo usa.

**Métricas.** Para cada procesamiento exitoso se guardan, además del desglose del servicio,
los kernels en el orden en que se lanzaron, con bloque, grid, hilos y milisegundos. Se
consultan con `GET /procesamientos/{id}/metricas` y, para toda una foto,
`GET /procesamientos/{id}/foto`. El contrato del servicio de GPU está en
[Servicio de filtros en GPU](../../docs/backend/servicio-gpu.md).

## Eventos en tiempo real

`GET /eventos` abre una conexión SSE (`text/event-stream`) por usuario. Los eventos se
emiten después de confirmar el cambio en la base de datos:

| Evento | Se emite cuando | Datos |
|---|---|---|
| `me_gusta` | Alguien da o quita un me gusta | `publicacionId`, `meGusta` (total) |
| `comentario_nuevo` | Se agrega un comentario | `publicacionId`, `comentarios` (total), `comentario` |
| `comentario_eliminado` | Se elimina un comentario | `publicacionId`, `comentarios` (total), `comentarioId` |
| `publicacion_nueva` | Se crea una publicación pública | `publicacionId`, `autorId` |

Funcionamiento:

- **Visibilidad.** El evento de una publicación pública llega a todos los usuarios con una
  conexión abierta; el de una privada, solo a su autor. El filtro usa la privacidad que
  tenía la publicación al emitirse el evento, sin consultar la base de datos. La publicación
  nueva sigue otra regla: nunca se emite si es privada y no se entrega a su autor, que ya la
  recibe en la respuesta de la creación.
- **Sin repetición.** El emisor es un `Sinks.Many` en memoria sin historial: quien se conecta
  después no recibe los eventos anteriores, de modo que un cambio posterior de privacidad
  no expone nada ya emitido.
- **Mantenimiento.** Al abrir la conexión se envía el comentario SSE `conectado` y, cada
  25 segundos, `mantenimiento`, para que los intermediarios no la cierren.
- **Clientes lentos.** Cada conexión retiene como máximo 256 eventos; al superarlos se
  descarta el más antiguo, y un evento retenido más de 5 segundos no se entrega.
- **Apagado.** Al detener la aplicación se cierran todas las conexiones.
- **Alcance.** El emisor vive en la memoria de una sola instancia del backend.

## Modelo de datos

El esquema está en [`infra/supabase/migrations/`](../../infra/supabase/migrations/) y se
describe completo en [Base de datos y Supabase](../../docs/base_de_datos/supabase.md).
Resumen de las relaciones:

```mermaid
erDiagram
    PERFILES ||--o{ PROCESAMIENTOS : realiza
    PROCESAMIENTOS ||--o| METRICAS_GPU : mide
    PROCESAMIENTOS ||--o{ KERNELS_LANZADOS : lanza
    PROCESAMIENTOS |o--o| PUBLICACIONES : "se publica como"
    PERFILES ||--o{ PUBLICACIONES : escribe
    PUBLICACIONES ||--o{ COMENTARIOS : recibe
    PUBLICACIONES ||--o{ ME_GUSTA : recibe
    PERFILES ||--o{ COMENTARIOS : escribe
    PERFILES ||--o{ ME_GUSTA : da
    PERFILES ||--o{ SEGUIDORES : sigue
```

- Cada cuenta de Supabase Auth tiene un perfil con el mismo identificador; el correo vive en
  Auth.
- La publicación apunta a la imagen resultado del procesamiento (`imagen_clave`) y no la
  copia. Si el procesamiento se elimina del historial, la publicación conserva su imagen.
- Las listas se paginan por cursor sobre `(fecha, id)`, con índices compuestos.
- Las imágenes se guardan en tres buckets: `originales` y `resultados` (privados, con URL
  firmadas) y `avatares` (público). La base almacena la ruta de cada archivo, no su URL.

### Paginación por cursor

Las listas devuelven `{ "elementos": [...], "siguienteCursor": "...", "hayMas": true }`. El
repositorio consulta una fila más que el límite para saber si quedan más sin una segunda
consulta. El cursor codifica la fecha y el id del último elemento entregado en Base64 URL;
para la app es un texto opaco. La consulta continúa desde esa posición: las listas de más nuevo a más antiguo piden los
elementos con `(fecha, id)` menor que el cursor, y la de comentarios, que va del más antiguo
al más nuevo, los pide con `(fecha, id)` mayor. Así una página no repite ni omite elementos
aunque se inserten otros entre solicitudes.

## Manejo de errores

Las fallas, incluidas las de seguridad, se responden como `application/problem+json`
(RFC 9457) con un campo `codigo` estable, que la app usa para decidir la alerta:

```json
{
  "type": "about:blank",
  "title": "Unprocessable Content",
  "status": 422,
  "detail": "El texto admite hasta 500 caracteres",
  "instance": "/api/publicaciones",
  "codigo": "campo_invalido",
  "campo": "texto"
}
```

- `ErrorApi` es la excepción de negocio: lleva el estado HTTP, el `codigo`, el detalle y,
  si corresponde, el `campo` al que se refiere. Los clientes de Storage y de GPU la usan
  para traducir sus fallas (`storage_no_disponible`, `gpu_no_disponible`, `cola_llena`,
  `tiempo_agotado`, `error_procesamiento`).
- `ManejadorErrores` traduce además los errores de validación y de la petición (cuerpo mal
  formado, tipo equivocado, archivo demasiado grande) y cualquier falla inesperada.
- Una falla inesperada responde `500 error_interno` sin detalles; la traza solo se registra
  en el servidor. La configuración del servidor tampoco incluye mensajes ni trazas.
- Un campo con tipo equivocado (por ejemplo, un número donde se espera texto) se rechaza con
  `400 cuerpo_invalido` y no se convierte en silencio.

El catálogo de códigos está en [api.md](api.md#errores).
