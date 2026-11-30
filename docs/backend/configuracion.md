# Configuración y ejecución del backend

**Estado:** parcialmente implementado. Existen `upsglam_backend/Dockerfile` e
`infra/docker-compose.yml` con los servicios `backend` y `gpu`. Las pruebas funcionales con
`curl` (sección 4) existen para todos los recursos y para la validación del aislamiento, de las
entradas inválidas, de la recuperación, del acceso y las funciones sociales, y del historial y las
métricas. Las pruebas de carga, estrés y rendimiento **no están
implementadas**.

## 1. Variables de entorno

El backend lee su configuración de variables de entorno. En Docker Compose se cargan desde
`infra/supabase/.env` ([supabase.md §2](../base_de_datos/supabase.md)), que no se versiona; la
plantilla es `infra/supabase/.env.example`.

| Variable | Obligatoria | Uso |
|---|---|---|
| `SUPABASE_URL` | Sí | Base de Storage y de las URL públicas de avatares (`upsglam.storage.url`) |
| `SUPABASE_SECRET_KEY` | Sí | Escritura, firma y eliminación en Storage; solo la lee `integracion/ClienteStorage` |
| `DB_R2DBC_URL`, `DB_USUARIO`, `DB_CLAVE` | Sí | Conexión R2DBC al pooler de sesión |
| `SUPABASE_JWT_ISSUER`, `SUPABASE_JWKS_URL` | Sí | Validación de los tokens (`upsglam.seguridad.emisor` y `upsglam.seguridad.jwks-url`) |
| `GPU_URL` | No | Dirección del servicio de GPU (`upsglam.gpu.url`); por defecto `http://localhost:8000`. En Compose vale `http://gpu:8000` |
| `PUERTO` | No | Puerto HTTP del backend; por defecto `8080` |

`SUPABASE_PUBLISHABLE_KEY` está en el mismo archivo, pero el backend no la utiliza.

`application.yaml` solo contiene referencias a estas variables (`${DB_R2DBC_URL}`) y valores
no secretos, como el tamaño del pool o los tiempos de espera.

| Propiedad | Valor | Motivo |
|---|---|---|
| Pool de R2DBC, máximo | 5 conexiones | Cada conexión ocupa una del pooler de sesión de Supabase |
| Tamaño máximo de la imagen | 25 MB | Igual que `MAX_MB` del servicio de GPU y que el bucket `originales` |
| Partes multipart en memoria | Sí, sin escritura en disco | Los archivos se leen como flujo de `PartEvent` y se reúnen en memoria ([supabase.md §5](../base_de_datos/supabase.md)) |
| Tamaño máximo de una parte multipart | 25 MB (`spring.webflux.multipart.max-disk-usage-per-part`) | Límite global del lector; cada ruta aplica además el suyo (2 MB en el avatar). El valor predeterminado de Spring, 1 MB, rechazaría antes cualquier imagen mayor |
| Tamaño máximo del avatar | 2 MB | Igual que el bucket `avatares` |
| Tiempos de Storage | 2 s para conectar y 15 s por operación | `upsglam.storage.tiempo-conexion` y `upsglam.storage.tiempo-respuesta` |
| Conversión de tipos en el JSON | Sin conversión de números ni booleanos a texto | Un tipo equivocado responde 400 `cuerpo_invalido` (`config/JacksonConfig` y `spring.jackson.mapper.allow-coercion-of-scalars`) |
| Tiempos del servicio de GPU | 5 s para conectar, 3 s para la consulta de salud, 120 s para procesar y 30 s para descargar el resultado | `upsglam.gpu.tiempo-conexion`, `tiempo-salud`, `tiempo-procesar` y `tiempo-descarga` |
| Conexiones inactivas con el servicio de GPU | Se descartan tras 3 s sin uso | `upsglam.gpu.tiempo-inactividad`; debe ser menor que el keep-alive del servicio (5 s, el predeterminado de uvicorn), para no reutilizar una conexión que el servicio ya cerró |
| Respuesta máxima del servicio de GPU | 50 MB en memoria | `upsglam.gpu.tamano-maximo-resultado`; es el límite del bucket `resultados` y evita el límite de 256 KB que Spring aplica por defecto |
| Difusión en tiempo real | Comentario de mantenimiento cada 25 s, 256 eventos retenidos por conexión y 5 s de antigüedad máxima | `upsglam.eventos.mantenimiento`, `capacidad` y `edad-maxima` |
| Catálogo de filtros | Seis filtros con sus parámetros | `upsglam.filtros.catalogo` en `application.yaml`; se comprueba al arrancar y una incoherencia (valor por defecto fuera de rango, tipo desconocido) impide iniciar |
| Vigencia de las URL firmadas | 3600 s | [supabase.md §5](../base_de_datos/supabase.md) |

## 2. Ejecución con Docker Compose

Es la forma de ejecución de referencia, la que se usa en las pruebas y en la demostración.

**Requisitos del servidor:** Docker con el complemento Compose, GPU NVIDIA con su controlador y
NVIDIA Container Toolkit. La imagen del servicio de GPU se construye previamente:

```bash
docker build -t upsglam-gpu:0.1 upsglam_gpu_service
```

Desde la raíz del repositorio:

```bash
docker compose -f infra/docker-compose.yml up -d --build
docker compose -f infra/docker-compose.yml ps
```

| Servicio | Imagen | Puerto publicado | Salud |
|---|---|---|---|
| `backend` | Construida desde `upsglam_backend/Dockerfile` | `8080` en todas las interfaces, para el teléfono en la red local | `GET /api/salud` |
| `gpu` | `upsglam-gpu:0.1`, sin construcción | `127.0.0.1:8000`, solo diagnóstico local | `GET /api/salud` del servicio |

- Ambos servicios comparten una red de Compose; el backend llega al servicio de GPU por
  `http://gpu:8000`.
- El servicio `gpu` reserva la GPU con `deploy.resources.reservations.devices`
  (`driver: nvidia`, `capabilities: [gpu]`).
- El backend arranca cuando el servicio `gpu` ya inició, sin esperar a que esté sano: si no hay
  GPU, las funciones sociales siguen disponibles y `GET /api/salud` informa `gpu:
  no_disponible`.
- Detener sin borrar datos: `docker compose -f infra/docker-compose.yml down`.
- Ambos servicios declaran una comprobación de salud (`docker compose ps` muestra `healthy`).
  La del backend consulta `GET /api/salud`, que responde 503 si la base de datos no responde; la
  del servicio de GPU consulta su propia ruta de salud, que responde 503 si no hay GPU.
- `GET /api/salud` del backend informa `gpu: ok` o `gpu: no_disponible` según la respuesta del
  servicio. Con el servicio de GPU detenido, el backend sigue atendiendo y responde 200 con
  `gpu: no_disponible`.

**Dockerfile del backend.** Multietapa: la primera etapa compila con JDK 21 y Maven Wrapper
(sin ejecutar las pruebas, que se corren con `./mvnw verify`); la final parte de un JRE 21,
contiene solo el JAR y se ejecuta con el usuario sin privilegios `app`. El archivo
`.dockerignore` excluye `target/` y los archivos `.env`, de modo que ninguna credencial entra
en la imagen: las variables se inyectan al ejecutar el contenedor.

## 3. Ejecución local sin contenedores

Para desarrollo, con el servicio de GPU en `http://localhost:8000`:

```bash
cd upsglam_backend
set -a; . ../infra/supabase/.env; set +a
./mvnw spring-boot:run
```

## 4. Pruebas

| Tipo | Comando | Dependencias externas |
|---|---|---|
| Unitarias y de controlador | `cd upsglam_backend && ./mvnw verify` | Ninguna; el perfil `test` usa valores ficticios de `src/test/resources/application-test.yaml` |

## 5. Aplicación móvil

La aplicación recibe al compilar:

```bash
flutter build apk \
  --dart-define=API_URL=http://<ip-del-servidor>:8080/api \
  --dart-define=SUPABASE_URL=… \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=…
```

El teléfono y el servidor deben estar en la misma red local, y el cortafuegos del servidor debe
permitir el puerto 8080.
