# Arquitectura del backend

## Propósito

El backend es el único componente que tiene las credenciales de servidor de Supabase y el único que
habla con el servicio de GPU. La aplicación Flutter no llama a la base de datos ni a Storage
directamente para las operaciones del dominio: pasa siempre por la API. Las excepciones son el
registro, el inicio de sesión y la descarga de imágenes, que usan Supabase Auth y las URL firmadas
que entrega el backend.

```mermaid
flowchart LR
    App["Aplicación Flutter"]
    Auth["Supabase Auth"]
    API["Backend (Spring WebFlux)"]
    BD[("PostgreSQL de Supabase")]
    Storage["Supabase Storage"]
    GPU["Servicio de GPU"]

    App -- "HTTP/JSON con token" --> API
    App -- "registro e inicio de sesión" --> Auth
    App -- "imágenes con URL firmada" --> Storage
    API -- "R2DBC" --> BD
    API -- "subida, descarga y firma" --> Storage
    API -- "procesamiento de imágenes" --> GPU
    API -. "valida tokens (JWKS)" .-> Auth
```

Todos los componentes salvo la aplicación móvil se ejecutan en el mismo servidor, con Docker Compose
(ver [configuracion.md](configuracion.md)). PostgreSQL, Storage y Auth son servicios de Supabase en
la nube.

## Tecnologías

| Componente | Uso |
|---|---|
| Java 21 y Spring Boot 4.2.0 ([pom.xml](../../upsglam_backend/pom.xml)) | Base de la aplicación |
| Spring WebFlux sobre Reactor Netty | Servidor HTTP no bloqueante |
| Spring Data R2DBC con `r2dbc-postgresql` | Acceso reactivo a PostgreSQL |
| Spring Security, servidor de recursos OAuth2 | Validación de los tokens de Supabase Auth |
| `WebClient` | Llamadas a Supabase Storage y al servicio de GPU |

## Paquetes

El código está en `ups.psn.jcr`. Hay un paquete por recurso y algunos paquetes transversales:

| Paquete | Responsabilidad |
|---|---|
| `config/` | Seguridad, `WebClient`, catálogo de filtros y propiedades tipadas (`@ConfigurationProperties` como records) |
| `comun/` | Errores (`ProblemDetail`), paginación por cursor y validación de subidas |
| `salud/` | Estado de la base de datos y del servicio de GPU |
| `perfiles/` | Perfil propio, perfiles ajenos, avatar y disponibilidad de nombres de usuario |
| `procesamientos/` | Filtros, procesamiento de fotos, historial, detalle y métricas |
| `publicaciones/` | Publicaciones, Inicio y publicaciones por usuario |
| `social/` | Me gusta, comentarios y seguidores |
| `eventos/` | Difusión en tiempo real con Server-Sent Events |
| `integracion/` | Clientes HTTP de Supabase Storage y del servicio de GPU |

Dentro de cada recurso, las clases se separan en capas:

| Capa | Responsabilidad | Qué no hace |
|---|---|---|
| `…Controller` | Define la ruta, toma el usuario del token, valida el formato de la entrada y devuelve el DTO | Reglas de negocio y acceso a datos |
| `…Service` | Reglas de negocio, propiedad de los datos y orden de los pasos | Conocer HTTP |
| `…Repository` | Consultas R2DBC (`DatabaseClient`) | Reglas de negocio |
| `dto/` | Records de entrada y salida | Lógica |
| `integracion/` | Clientes de Storage y de la GPU, con tiempos de espera y traducción de errores | Decidir qué ve la aplicación |

Las dependencias van en un solo sentido, de controlador a servicio y de servicio a repositorio o
cliente. Las filas de la base se transforman en DTO antes de salir de la API.

## Flujo de un procesamiento

`POST /api/procesamientos` es la operación central. Recibe una foto y un filtro, y combina la base de
datos, Storage y la GPU. Sus rutas y cuerpos están en [api-procesamientos.md](api-procesamientos.md).

```mermaid
sequenceDiagram
    participant App as Aplicación
    participant API as Backend
    participant BD as PostgreSQL
    participant St as Storage
    participant GPU as Servicio de GPU

    App->>API: Foto y filtro
    API->>BD: Registra el procesamiento en curso
    API->>St: Sube el original
    API->>GPU: Envía la imagen
    GPU-->>API: Resultado
    API->>St: Sube el resultado
    API->>BD: Marca como lista y guarda métricas
    API-->>App: 201 con las URL del original y del resultado
```

Los pasos, en orden:

1. **Recepción.** La foto llega como `multipart/form-data` y se lee en memoria, con un límite de
   25 MB. No se escribe en disco.
2. **Validación.** Se identifica el formato por los bytes del archivo y se comprueban el filtro y sus
   parámetros con el catálogo. Una entrada no válida se responde sin registrar nada ni llamar a
   Storage.
3. **Registro.** Se crea la fila del procesamiento en estado `aplicando`, con el filtro y los
   parámetros pedidos. Así el historial muestra también los intentos en curso.
4. **Original.** La foto se sube a Storage, en una carpeta del usuario. Storage no sobrescribe
   archivos existentes.
5. **GPU.** Se envía la imagen al servicio de GPU. La respuesta debe traer el tamaño, el tiempo de
   proceso y los kernels usados; si falta algo, el procesamiento falla.
6. **Resultado.** El backend descarga el resultado del servicio, comprueba que sea un JPEG y lo sube
   a Storage, en la carpeta del usuario.
7. **Persistencia.** En una sola transacción, el procesamiento pasa a `lista` con sus parámetros
   aplicados, el tamaño de la imagen, la fecha de fin, los kernels y las métricas de tiempo. Si algo
   falla en esa transacción, no queda ningún cambio parcial.
8. **Respuesta.** Se responde 201 con las URL firmadas del original y del resultado.

**Fallos.** Un error del servicio de GPU, de Storage o de la base de datos deja el procesamiento en
`fallo`, con un código de error. Si el servicio de GPU respondió con error, la fila guarda el
identificador de su solicitud, de modo que se puede localizar en sus registros. Si se subió el
resultado antes del fallo, se elimina; el original se conserva. Ningún intento fallido aparece como
exitoso. Si la aplicación cierra la conexión durante el procesamiento, la fila termina en `fallo` con
el código `solicitud_cancelada`. Los pasos que modifican el historial no se interrumpen a mitad.

**Varios procesamientos de una misma foto.** Un procesamiento puede partir de un original ya subido
en lugar de una imagen nueva. La solicitud envía la parte `originalDe` en vez de `imagen`, y el
backend reutiliza el archivo original. Si ya existe un resultado terminado con el mismo filtro y
parámetros, se devuelve ese resultado; si hay uno en curso, se responde 409. Eliminar un
procesamiento borra el original de Storage solo cuando ningún otro procesamiento lo usa.

**Historial por foto.** `GET /api/historial/fotos` muestra una entrada por foto, con su procesamiento
más reciente, y la paginación cuenta fotos, no procesamientos. `GET /api/procesamientos/{id}/foto`
devuelve la ficha de una foto con todos sus procesamientos, sus métricas y sus kernels. La lista de
fotos y la ficha usan la misma clave del original, así que no hacen falta tablas adicionales.

## Concurrencia

- Todas las operaciones devuelven `Mono` o `Flux`. El backend no usa JDBC, `RestTemplate` ni llamadas
  bloqueantes. Una petición que espera a la GPU no ocupa un hilo.
- Los tiempos de espera de `WebClient` están en `application.yaml`
  ([configuracion.md](configuracion.md#propiedades-de-applicationyaml)). Para la GPU son 5 s para
  conectar, 3 s para la consulta de salud, 120 s para procesar y 30 s para descargar el resultado.
  Para Storage son 2 s para conectar y 15 s por operación.
- El servicio de GPU atiende una solicitud por vez y tiene una cola acotada
  ([servicio-gpu.md](servicio-gpu.md)). El backend no añade cola propia: si el servicio responde que la
  cola está llena, el backend registra el fallo y responde 429 a la aplicación.
- El pool de R2DBC tiene como máximo 10 conexiones (variable `DB_POOL_MAX`). El pooler de sesión de Supabase reserva una conexión
  de PostgreSQL por cada una.
- Cada integración tiene su propio `WebClient` (`clienteWebGpu` y `clienteWebStorage`), y las conexiones
  inactivas con la GPU se descartan antes de que el servicio las cierre.

## Tiempo real

Los me gusta, los comentarios y las publicaciones públicas nuevas se difunden con Server-Sent Events
en `GET /api/eventos` (detalle en [api-social.md](api-social.md)).

- **Emisión.** Después de confirmar un cambio en la base, `SocialService` o `PublicacionesService`
  emiten un evento en un `Sinks.Many` de multidifusión (`eventos/EmisorEventosSse`). Si la emisión
  falla, se registra y la respuesta de la operación no cambia.
- **Entrega.** Cada conexión recibe solo los eventos de las publicaciones que su usuario puede ver:
  las públicas llegan a todos los usuarios conectados y las privadas, solo a su autor. El evento lleva
  la visibilidad que tenía al emitirse, así que el filtro no consulta la base.
- **Conexión.** Al abrir la conexión llega un comentario inicial y después un comentario de
  mantenimiento cada 25 s. Cada conexión retiene hasta 256 eventos y descarta los de más de 5 s de
  antigüedad, para que un cliente lento no acumule memoria.
- **Cierre.** Un evento no se guarda para quien se conecta después. Al cerrarse el contexto de
  Spring, el emisor completa el flujo y las conexiones terminan antes de que el servidor espere a
  las peticiones activas.

## Registros

Cada procesamiento deja una línea en el registro con `procesamientoId`, `gpuSolicitudId`, usuario,
filtro, estado y `ms_total_api`. El mismo `gpuSolicitudId` aparece en los registros del servicio de
GPU, lo que permite seguir una solicitud de un extremo a otro. Los clientes HTTP no escriben el cuerpo
de las respuestas de error de Storage ni de la GPU en los registros.

## Contenedores

El backend se construye con [upsglam_backend/Dockerfile](../../upsglam_backend/Dockerfile) en dos
etapas: la primera compila con JDK 21 y la segunda solo conserva el JRE, el JAR y un usuario sin
privilegios. Dentro de la red de Compose, el backend llega al servicio de GPU por su nombre (`gpu`).
La composición completa está en [infra/docker-compose.yml](../../infra/docker-compose.yml) y se
describe en [configuracion.md](configuracion.md).
