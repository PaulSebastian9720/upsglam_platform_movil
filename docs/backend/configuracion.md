# Configuración y ejecución del backend

El backend toma su configuración de variables de entorno. Las propiedades de
[application.yaml](../../upsglam_backend/src/main/resources/application.yaml) solo referencian esas
variables o declaran valores que no son secretos, como los tiempos de espera y los tamaños.

## Variables de entorno

En Docker Compose, las variables se cargan desde `infra/supabase/.env`. Ese archivo no se versiona;
la plantilla con los nombres y el origen de cada valor es `infra/supabase/.env.example`, y los valores
de Supabase se copian desde su panel ([base de datos](../base_de_datos/supabase.md)).

| Variable | Obligatoria | Uso |
|---|---|---|
| `SUPABASE_URL` | Sí | Dirección del proyecto. Base de Storage y de las URL públicas de los avatares (`upsglam.storage.url`) |
| `SUPABASE_SECRET_KEY` | Sí | Clave secreta para escribir, firmar y eliminar en Storage. La lee solo `integracion/ClienteStorage` |
| `DB_R2DBC_URL`, `DB_USUARIO`, `DB_CLAVE` | Sí | Conexión R2DBC a PostgreSQL, a través del pooler de sesión de Supabase |
| `SUPABASE_JWT_ISSUER`, `SUPABASE_JWKS_URL` | Sí | Emisor esperado de los tokens y dirección de las llaves públicas (`upsglam.seguridad`) |
| `GPU_URL` | No | Dirección del servicio de GPU (`upsglam.gpu.url`). Por defecto, `http://localhost:8000`; en Compose, `http://gpu:8000` |
| `PUERTO` | No | Puerto HTTP del backend. Por defecto, `8080` |

`infra/supabase/.env.example` también incluye `SUPABASE_PUBLISHABLE_KEY`. El backend no la lee: la usa
la aplicación móvil.

## Propiedades de application.yaml

Estas propiedades tienen un valor fijo que conviene conocer antes de cambiarlo:

| Propiedad | Valor | Motivo |
|---|---|---|
| `spring.r2dbc.pool.max-size` | 10 (`DB_POOL_MAX`) | Cada conexión ocupa una del pooler de sesión de Supabase |
| `spring.webflux.multipart.max-disk-usage-per-part` | 25 MB | Tamaño de la imagen más grande que admite la API. El valor por defecto de Spring, 1 MB, rechazaría cualquier foto; cada ruta aplica además su límite, como los 2 MB del avatar |
| `spring.jackson.mapper.allow-coercion-of-scalars` | `false` | Un tipo equivocado en el JSON responde 400 `cuerpo_invalido` en lugar de convertirse en silencio |
| `upsglam.gpu.tiempo-conexion` / `tiempo-salud` / `tiempo-procesar` / `tiempo-descarga` | 5 s / 3 s / 120 s / 30 s | `procesar` incluye la espera en la cola de la GPU; la descarga del resultado es una lectura corta |
| `upsglam.gpu.tiempo-inactividad` | 3 s | Menor que el keep-alive del servicio de GPU (5 s), para no reutilizar una conexión que ese servicio ya cerró |
| `upsglam.gpu.tamano-maximo-resultado` | 50 MB | Límite del bucket de resultados. El valor por defecto de `WebClient`, 256 KB, rechazaría cualquier resultado |
| `upsglam.storage.tiempo-conexion` / `tiempo-respuesta` | 2 s / 15 s | Conexión y cada operación con Storage |
| `upsglam.eventos.mantenimiento` / `capacidad` / `edad-maxima` | 25 s / 256 / 5 s | Comentario de mantenimiento del flujo SSE y límites de eventos retenidos por conexión |
| `upsglam.filtros.catalogo` | Seis filtros con sus parámetros | Catálogo que se comprueba al arrancar; un valor por defecto fuera de rango impide iniciar la aplicación |

`server.error.include-message` y `include-stacktrace` están en `never`, así que las respuestas de error
no incluyen el texto de las excepciones.

## Imagen del backend

El [Dockerfile](../../upsglam_backend/Dockerfile) construye la imagen en dos etapas:

| Etapa | Base | Qué hace |
|---|---|---|
| `construccion` | `eclipse-temurin:21-jdk-noble` | Descarga las dependencias y empaqueta el JAR con `-DskipTests` |
| Final | `eclipse-temurin:21-jre-noble` | Solo el JRE, el JAR y un usuario del sistema llamado `app` |

- Las dependencias se descargan antes de copiar `src/`. Mientras no cambie el `pom.xml`, esa capa se
  reutiliza y la compilación tarda menos.
- El contenedor se ejecuta con `USER app`, sin privilegios. La JVM usa hasta el 75 % de la memoria del
  contenedor (`-XX:MaxRAMPercentage=75`).
- El puerto 8080 queda expuesto. La imagen trae su comprobación de salud contra `/api/salud` cada 30 s;
  Compose la repite cada 10 s.

El [.dockerignore](../../upsglam_backend/.dockerignore) deja fuera del contexto de construcción:

| Excluido | Motivo |
|---|---|
| `target/`, `HELP.md` | Artefactos generados |
| `.git`, `.gitignore`, `.gitattributes` | Historial del repositorio |
| `.idea/`, `.vscode/`, `*.iml` | Configuración de editores |
| `.env`, `.env.*` | Secretos. Las credenciales llegan en tiempo de ejecución, no en la imagen |
| `Dockerfile`, `.dockerignore` | No forman parte de la aplicación |

Para construir solo la imagen del backend, desde la raíz del repositorio:

```bash
docker build -t upsglam-backend upsglam_backend
```

El `Dockerfile` no ejecuta las pruebas. Conviene correr `./mvnw verify` antes de construir la imagen
(ver [Compilar, ejecutar y probar](desarrollo.md#compilar-ejecutar-y-probar)).

## Ejecución con Docker Compose

Es la forma de ejecución de referencia, la que se usa en el servidor de demostración. Requiere Docker
con el complemento Compose, una GPU NVIDIA con su controlador y NVIDIA Container Toolkit.

La imagen del servicio de GPU se construye antes, una sola vez:

```bash
docker build -t upsglam-gpu:0.1 upsglam_gpu_service
```

Desde la raíz del repositorio:

```bash
docker compose -f infra/docker-compose.yml up -d --build
docker compose -f infra/docker-compose.yml ps
docker compose -f infra/docker-compose.yml down
```

`up -d --build` construye la imagen del backend y arranca los dos servicios. `ps` muestra su estado;
`down` los detiene sin borrar datos, porque los datos están en Supabase.

| Servicio | Imagen | Puerto publicado | Comprobación de salud |
|---|---|---|---|
| `backend` | Se construye desde `upsglam_backend/Dockerfile` | `8080` en todas las interfaces, para que el teléfono llegue por la red local | `GET /api/salud` |
| `gpu` | `upsglam-gpu:0.1`, sin construcción | `127.0.0.1:8000`, solo para diagnóstico en el servidor | Consulta de salud del propio servicio |

- Los dos servicios comparten la red de Compose. El backend llega a la GPU por `http://gpu:8000`.
- El servicio `gpu` reserva la GPU mediante `deploy.resources.reservations.devices`.
- El backend arranca cuando el servicio `gpu` ya se ha iniciado, sin esperar a que esté sano. Sin GPU,
  el backend sigue atendiendo todas las rutas que no dependen de ella.
- `GET /api/salud` responde 200 con `estado: ok` si PostgreSQL responde. Si la GPU no responde, el
  campo `gpu` vale `no_disponible` y la respuesta sigue siendo 200. Si PostgreSQL no responde, la
  respuesta es 503.

### Comprobar y detener

```bash
docker compose -f infra/docker-compose.yml ps
curl http://localhost:8080/api/salud
docker compose -f infra/docker-compose.yml logs -f backend
```

En `ps`, la columna `STATUS` del backend debe mostrar `healthy`. La respuesta de `/api/salud` tiene
esta forma:

```json
{ "estado": "ok", "baseDeDatos": "ok", "gpu": "ok" }
```

El servicio de GPU tiene su propia comprobación en `http://localhost:8000/api/salud`, solo desde el
equipo anfitrión. `down` detiene y elimina los contenedores y la red del proyecto, y conserva las
imágenes.

## Ejecución local sin contenedores

Para desarrollo, con el servicio de GPU accesible en `http://localhost:8000`:

```bash
cd upsglam_backend
set -a; . ../infra/supabase/.env; set +a
./mvnw spring-boot:run
```

El comando `set -a` exporta las variables del archivo a la sesión de la shell. En Windows, use Git Bash o
WSL para este comando. El backend queda en `http://localhost:8080/api`.

## Pruebas

```bash
cd upsglam_backend
./mvnw verify
```

Las pruebas están en `upsglam_backend/src/test/java/` y cubren controladores, servicios, la
configuración de seguridad y los clientes de GPU y de Storage. El perfil `test` se activa desde
`src/test/resources/application.properties` y sustituye las variables de conexión y de Supabase por
valores ficticios definidos en `src/test/resources/application-test.yaml`, según indica el propio
archivo.

Las pruebas de carga, de estrés y de rendimiento no se han escrito.

El `Dockerfile` no ejecuta las pruebas: la imagen se construye con `-DskipTests`, así que conviene
correr `./mvnw verify` antes de construirla.

## Aplicación móvil

La aplicación recibe su configuración al compilarse, con `--dart-define`:

```bash
flutter build apk \
  --dart-define=API_URL=http://<ip-del-servidor>:8080/api \
  --dart-define=SUPABASE_URL=… \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=…
```

`API_URL` es la base de la API, que incluye `/api`. `SUPABASE_URL` y `SUPABASE_PUBLISHABLE_KEY` son los
datos públicos de Supabase Auth. El teléfono y el servidor deben estar en la misma red local, y el
cortafuegos del servidor debe permitir el puerto 8080.

Un emulador de Android llega al equipo anfitrión en `10.0.2.2`, así que para él `API_URL` vale
`http://10.0.2.2:8080/api`.
