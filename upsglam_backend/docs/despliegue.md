# Despliegue

## Servicios

El archivo [`infra/docker-compose.yml`](../../infra/docker-compose.yml) define dos servicios.
Supabase (Auth, PostgreSQL y Storage) es un servicio externo y no se ejecuta en contenedores.

| Servicio | Imagen | Puerto | Función |
|---|---|---|---|
| `gpu` | `upsglam-gpu:0.1` (construida de antemano a partir de `upsglam_gpu_service/`) | `127.0.0.1:8000`, solo para diagnóstico local | Filtros de imagen en GPU. Reserva todas las GPU de NVIDIA |
| `backend` | `upsglam-backend:0.1` (se construye con `upsglam_backend/Dockerfile`) | `8080`, en todas las interfaces | API REST de UPSGlam |

- El backend lee las credenciales de `infra/supabase/.env` y recibe `GPU_URL=http://gpu:8000`
  por el Compose.
- El backend espera a que el servicio de GPU haya iniciado, no a que esté sano. Sin GPU, el
  backend sigue atendiendo las funciones sociales y `GET /api/salud` informa
  `gpu: no_disponible`.
- Ambos servicios se reinician solos (`unless-stopped`) y tienen comprobación de salud.

### Imagen del backend

El `Dockerfile` tiene dos etapas:

1. Compilación con JDK 21 y el Maven Wrapper. Las dependencias se descargan antes de copiar
   el código, para reutilizar esa capa mientras no cambie el `pom.xml`.
2. Ejecución con solo el JRE 21, el JAR y un usuario sin privilegios (`app`). La JVM usa hasta
   el 75 % de la memoria del contenedor.

## Requisitos

- Docker con el complemento Compose.
- NVIDIA Container Toolkit para el servicio `gpu`.
- Las migraciones de [`infra/supabase/`](../../infra/supabase/) aplicadas al proyecto de
  Supabase ([procedimiento](../../docs/base_de_datos/supabase.md)).
- El archivo `infra/supabase/.env`, copiado de `.env.example` y completado con las
  credenciales del proyecto. No se versiona.

## Puesta en marcha

Desde la raíz del repositorio:

```bash
docker build -t upsglam-gpu:0.1 upsglam_gpu_service
```
```bash
docker compose -f infra/docker-compose.yml up -d --build
```
```bash
docker compose -f infra/docker-compose.yml ps
```

Para ver los registros del backend:

```bash
docker compose -f infra/docker-compose.yml logs -f backend
```

Para detener los servicios:

```bash
docker compose -f infra/docker-compose.yml down
```

## Variables de entorno

Solo se indican nombres y propósito. Los valores se guardan en `infra/supabase/.env`, que no
se versiona, y nunca se escriben en el repositorio ni en los registros.

| Variable | Obligatoria | Propósito |
|---|---|---|
| `DB_R2DBC_URL` | Sí | URL R2DBC del pooler de sesión de PostgreSQL |
| `DB_USUARIO` | Sí | Usuario de la base de datos |
| `DB_CLAVE` | Sí | Contraseña de la base de datos |
| `SUPABASE_URL` | Sí | Dirección del proyecto de Supabase, base de Storage y de las URL firmadas |
| `SUPABASE_SECRET_KEY` | Sí | Clave secreta de Supabase, solo para Storage. No sale del backend |
| `SUPABASE_JWT_ISSUER` | Sí | Emisor esperado de los tokens (claim `iss`) |
| `SUPABASE_JWKS_URL` | Sí | Dirección de las claves públicas con las que se verifica la firma |
| `GPU_URL` | No | Dirección del servicio de GPU. Por defecto, `http://localhost:8000`; el Compose la fija en `http://gpu:8000` |
| `PUERTO` | No | Puerto del backend. Por defecto, `8080` |

`infra/supabase/.env` incluye además `SUPABASE_PUBLISHABLE_KEY`, que el backend no usa: es la
clave pública que recibe la aplicación móvil al compilarse.

La guía de dónde obtener cada valor está en
[Base de datos y Supabase](../../docs/base_de_datos/supabase.md).

## Parámetros de la aplicación

Los valores por defecto de `src/main/resources/application.yaml` pueden sobrescribirse con
las variables de entorno que Spring Boot asocia a cada propiedad (por ejemplo,
`UPSGLAM_GPU_TIEMPO_PROCESAR`).

| Propiedad | Valor | Descripción |
|---|---|---|
| `spring.webflux.base-path` | `/api` | Prefijo de todas las rutas |
| `spring.r2dbc.pool.max-size` | 5 | Conexiones máximas; pequeño por el pooler de sesión |
| `spring.r2dbc.pool.max-acquire-time` | 10 s | Espera máxima por una conexión del pool |
| `upsglam.gpu.tiempo-conexion` | 5 s | Apertura de la conexión con el servicio de GPU |
| `upsglam.gpu.tiempo-salud` | 3 s | Consulta de salud |
| `upsglam.gpu.tiempo-procesar` | 120 s | Aplicar un filtro, incluida la espera en la cola del servicio |
| `upsglam.gpu.tiempo-descarga` | 30 s | Descarga del resultado |
| `upsglam.gpu.tiempo-inactividad` | 3 s | Una conexión sin uso se descarta antes de que el servicio la cierre |
| `upsglam.storage.tiempo-conexion` | 2 s | Apertura de la conexión con Storage |
| `upsglam.storage.tiempo-respuesta` | 15 s | Cada operación de Storage |
| `upsglam.eventos.mantenimiento` | 25 s | Intervalo del comentario que mantiene viva la conexión SSE |
| `upsglam.eventos.capacidad` | 256 | Eventos retenidos por conexión lenta |
| `upsglam.eventos.edad-maxima` | 5 s | Antigüedad máxima con la que un evento retenido se entrega |
| `upsglam.filtros.catalogo` | Seis filtros | Catálogo de filtros y parámetros; debe coincidir con el del servicio de GPU |

El catálogo se comprueba al arrancar: uno incoherente (un valor por defecto fuera de sus
límites, un tipo desconocido) impide iniciar la aplicación.

## Comprobación de salud

```bash
curl http://localhost:8080/api/salud
```

```json
{ "estado": "ok", "baseDeDatos": "ok", "gpu": "ok" }
```

| Resultado | Significado |
|---|---|
| `200` con `gpu: ok` | Todo disponible |
| `200` con `gpu: no_disponible` | La base de datos responde, pero el servicio de GPU no. Las funciones sociales siguen disponibles; aplicar filtros responde `503 gpu_no_disponible` |
| `503` | La base de datos no responde |

Esta misma ruta es la comprobación de salud de Docker del backend (`docker compose ps` muestra
`healthy` cuando responde). El servicio de GPU responde su propia comprobación en
`http://localhost:8000/api/salud`.

## Uso en la red local con la app

Para que un teléfono use el backend de un equipo de la misma red:

1. Se levantan los servicios con el Compose, que publica el puerto 8080 en todas las
   interfaces.
2. El equipo debe aceptar conexiones entrantes por el puerto 8080 desde la red local
   (cortafuegos).
3. Se obtiene la IP del equipo en esa red (por ejemplo, `192.168.1.50`) y se comprueba desde
   otro dispositivo: `curl http://192.168.1.50:8080/api/salud`.
4. La aplicación recibe la dirección al compilarse, con
   `--dart-define=API_URL=http://192.168.1.50:8080/api`. Un emulador de Android alcanza el
   equipo anfitrión en `10.0.2.2`.

El APK de publicación solo permite `http` hacia el host de `API_URL`, por lo que solo sirve
para el servidor con cuya dirección se construyó. El procedimiento completo está en
[docs/frontend/reglas/07-sesion-y-token.md](../../docs/frontend/reglas/07-sesion-y-token.md).
Como el tráfico va sin cifrar en la red local, ver las limitaciones de
[seguridad.md](seguridad.md#limitaciones-conocidas).

## Ejecución sin Docker

Para desarrollo, el backend puede ejecutarse directamente con el Maven Wrapper (ver el
[README](../README.md#arranque-local)). Requiere JDK 21 y el servicio de GPU en
`GPU_URL`, que por defecto es `http://localhost:8000`.
