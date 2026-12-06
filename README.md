# UPSGlam

Red social de fotografías de la Universidad Politécnica Salesiana en la que los filtros se
calculan en la GPU. Cada persona toma o elige una foto, aplica un filtro con el nivel que
prefiera, la publica y recibe me gusta y comentarios al instante. El procesamiento de
imagen no ocurre en el teléfono: lo ejecutan kernels propios escritos con PyCUDA en un
servicio dedicado.

![Flutter](https://img.shields.io/badge/Flutter-3.41-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.11-0175C2?logo=dart&logoColor=white)
![Java](https://img.shields.io/badge/Java-21-ED8B00?logo=openjdk&logoColor=white)
![Spring Boot](https://img.shields.io/badge/Spring_Boot-4.2.0-6DB33F?logo=springboot&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)
![CUDA](https://img.shields.io/badge/CUDA-12.9-76B900?logo=nvidia&logoColor=white)
![PyCUDA](https://img.shields.io/badge/PyCUDA-2026.1-76B900?logo=nvidia&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-0.165-009688?logo=fastapi&logoColor=white)
![Supabase](https://img.shields.io/badge/Supabase-Auth_%7C_Storage_%7C_PostgreSQL-3FCF8E?logo=supabase&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)

<table>
  <tr>
    <td align="center" width="33%"><img src="docs/readme/inicio.webp" alt="Pantalla de Inicio con una publicación filtrada" width="240"></td>
    <td align="center" width="33%"><img src="docs/readme/editar.webp" alt="Pantalla Editar con la fila de filtros" width="240"></td>
    <td align="center" width="33%"><img src="docs/readme/ficha.webp" alt="Ficha técnica de GPU de un filtro" width="240"></td>
  </tr>
  <tr>
    <td align="center"><b>Inicio</b><br>publicaciones de las personas a las que se sigue</td>
    <td align="center"><b>Editar</b><br>filtros con vista previa sobre la foto</td>
    <td align="center"><b>Ficha técnica</b><br>datos de GPU de cada filtro aplicado</td>
  </tr>
</table>

## Qué puede hacer una persona

- **Crear una cuenta y entrar** con correo y contraseña, con perfil propio, nombre de
  usuario, descripción y avatar.
- **Tomar una foto o elegirla de la galería**, con la cámara del teléfono y la
  optimización previa de la imagen.
- **Aplicar filtros en la GPU**: media, nitidez, Laplaciano, Cromática, relieve y UPS. Cada
  filtro ofrece varios niveles, que se eligen con una miniatura de ejemplo, y los
  resultados ya calculados se reutilizan sin volver a pedirlos.
- **Publicar** el resultado con una descripción, o guardarlo en la galería del teléfono.
- **Explorar Inicio**, una cronología de publicaciones con paginación y con zoom sobre las
  imágenes.
- **Dar me gusta y comentar**, y ver cómo cambian los contadores y la lista de
  comentarios en tiempo real, sin recargar, cuando otra persona interactúa.
- **Seguir a otras personas** y visitar sus perfiles, con su cuadrícula de publicaciones.
- **Consultar el historial** agrupado por foto, con todos los filtros que se le aplicaron.
  La página de cada foto incluye la ficha técnica de GPU: tamaño, reparto en bloques e
  hilos, tiempo de cada kernel y desglose del tiempo total.

## Componentes

| Componente | Carpeta | Descripción | Documentación |
|---|---|---|---|
| Aplicación móvil | [`upsglam_movil/`](upsglam_movil/) | Flutter para Android e iOS: cámara, editor de filtros, Inicio, perfiles, historial y tiempo real | [README](upsglam_movil/README.md), [reglas del frontend](docs/frontend/reglas/README.md) |
| Backend | [`upsglam_backend/`](upsglam_backend/) | API REST reactiva con Spring WebFlux, R2DBC y seguridad con JWT; difunde eventos por SSE | [README](upsglam_backend/README.md), [documentación del backend](upsglam_backend/docs/arquitectura.md) |
| Servicio de GPU | [`upsglam_gpu_service/`](upsglam_gpu_service/) | FastAPI y PyCUDA: seis filtros con kernels propios y métricas por ejecución | [README](upsglam_gpu_service/README.md), [servicio de filtros](docs/backend/servicio-gpu.md) |
| Base de datos y Supabase | [`infra/supabase/`](infra/supabase/) | Migraciones SQL, Storage y Auth | [Base de datos y Supabase](docs/base_de_datos/supabase.md) |
| Despliegue | [`infra/docker-compose.yml`](infra/docker-compose.yml) | Compose con el backend y el servicio de GPU | [Despliegue del backend](upsglam_backend/docs/despliegue.md) |

## Puesta en marcha

### Requisitos

- Docker con Compose y, para el servicio de GPU, una GPU NVIDIA con NVIDIA Container
  Toolkit.
- Un proyecto de Supabase con las migraciones de [`infra/supabase/migrations/`](infra/supabase/migrations/)
  aplicadas.
- Flutter 3.41 (Dart 3.11) y un emulador o teléfono Android para la aplicación.

### 1. Credenciales

Se copia la plantilla `infra/supabase/.env.example` a `infra/supabase/.env`, que git
ignora, y se completan sus variables: `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`,
`SUPABASE_SECRET_KEY`, `DB_R2DBC_URL`, `DB_USUARIO`, `DB_CLAVE`, `SUPABASE_JWT_ISSUER` y
`SUPABASE_JWKS_URL`. Qué guarda cada una está en
[Base de datos y Supabase](docs/base_de_datos/supabase.md). La clave secreta solo la usa
el backend.

### 2. Servicio de GPU y backend

```bash
docker build -t upsglam-gpu:0.1 upsglam_gpu_service
```
```bash
docker compose -f infra/docker-compose.yml up -d --build
```
```bash
curl http://localhost:8080/api/salud
```

La API queda en `http://localhost:8080/api`. Sin GPU disponible, el backend sigue
atendiendo las funciones sociales y la ruta de salud informa `gpu: no_disponible`.

### 3. Aplicación móvil

Desde `upsglam_movil/`, con las tres variables que la aplicación necesita al compilar
(`API_URL`, `SUPABASE_URL` y `SUPABASE_PUBLISHABLE_KEY`):

```bash
flutter pub get
```
```bash
flutter run \
  --dart-define=API_URL=http://10.0.2.2:8080/api \
  --dart-define=SUPABASE_URL=<url del proyecto> \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<clave publicable>
```

`10.0.2.2` es la dirección del equipo anfitrión desde el emulador de Android. En un
teléfono real, `API_URL` apunta a la IP del equipo en la red local. El detalle, incluido
el APK de publicación, está en [upsglam_movil/README.md](upsglam_movil/README.md).

## Documentación

| Documento | Contenido |
|---|---|
| [docs/frontend/reglas/](docs/frontend/reglas/README.md) | Normas de diseño y desarrollo de la aplicación móvil |
| [upsglam_backend/docs/](upsglam_backend/README.md#documentación) | Arquitectura, API, seguridad y despliegue del backend |
| [docs/backend/servicio-gpu.md](docs/backend/servicio-gpu.md) | Filtros, ejecución en GPU, contrato y validación del servicio |
| [docs/base_de_datos/supabase.md](docs/base_de_datos/supabase.md) | Modelo relacional, Storage y Auth |

## Autores

| Nombre | GitHub | Correo |
|---|---|---|
| Paul Sebastian | [@PaulSebastian9720](https://github.com/PaulSebastian9720) | pnaspudv@est.ups.edu.ec |
| Jennyfer Ramírez | [@jennyfer04ramirez](https://github.com/jennyfer04ramirez) | jr.6311.camm@gmail.com |
