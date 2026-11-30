# UPSGlam Backend

API REST reactiva de UPSGlam. Atiende a la aplicación móvil: valida a cada usuario con el
token de Supabase Auth, guarda perfiles, publicaciones, comentarios y seguidores en
PostgreSQL, almacena las imágenes en Supabase Storage y delega los filtros de imagen en el
servicio de GPU. También difunde en tiempo real los me gusta, los comentarios y las publicaciones nuevas mediante SSE.

![Java](https://img.shields.io/badge/Java-21-ED8B00?logo=openjdk&logoColor=white)
![Spring Boot](https://img.shields.io/badge/Spring_Boot-4.2.0-6DB33F?logo=springboot&logoColor=white)
![Spring WebFlux](https://img.shields.io/badge/Spring_WebFlux-7.1-6DB33F?logo=spring&logoColor=white)
![Spring Security](https://img.shields.io/badge/Spring_Security-7.2-6DB33F?logo=springsecurity&logoColor=white)
![Reactor](https://img.shields.io/badge/Reactor-3.9-6DB33F?logo=spring&logoColor=white)
![R2DBC](https://img.shields.io/badge/R2DBC_PostgreSQL-1.1-336791?logo=postgresql&logoColor=white)
![Maven](https://img.shields.io/badge/Maven-3.10-C71A36?logo=apachemaven&logoColor=white)
![Supabase](https://img.shields.io/badge/Supabase-Auth_%7C_Storage_%7C_PostgreSQL-3FCF8E?logo=supabase&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)

## Papel en el sistema

La aplicación móvil solo se comunica con el backend. El backend es el único componente que
usa la clave secreta de Supabase y el único que se comunica con el servicio de GPU.

```mermaid
flowchart LR
    App["Aplicación móvil"] -->|"HTTP + JWT"| API["Backend<br/>(Spring WebFlux)"]
    App -.->|"inicio de sesión"| Auth["Supabase Auth"]
    API -->|"R2DBC"| DB[("PostgreSQL<br/>(Supabase)")]
    API -->|"HTTPS"| St["Supabase Storage"]
    API -->|"HTTP"| GPU["Servicio de GPU<br/>(FastAPI + PyCUDA)"]
    API -.->|"claves públicas (JWKS)"| Auth
```

## Tecnologías y bibliotecas

| Tecnología | Versión | Para qué |
|---|---|---|
| Java | 21 | Lenguaje y plataforma de ejecución |
| Spring Boot | 4.2.0 | Configuración y arranque |
| Spring WebFlux | 7.1.0 | API REST y SSE sin bloqueo |
| Reactor Netty | 1.4.0 | Servidor HTTP y cliente web sin bloqueo |
| Project Reactor | 3.9.0 | `Mono` y `Flux` |
| Spring Security | 7.2.0 | Servidor de recursos OAuth 2.0 con JWT (ES256) |
| Nimbus JOSE + JWT | 10.9.1 | Validación de las firmas de los tokens |
| Spring Data R2DBC y Spring R2DBC | 4.2.0 y 7.1.0 | Acceso reactivo a PostgreSQL con `DatabaseClient` |
| r2dbc-postgresql | 1.1.3 | Controlador de PostgreSQL |
| r2dbc-pool | 1.0.2 | Pool de conexiones |
| PostgreSQL JDBC | 42.7.14 | Controlador que aporta el starter de R2DBC; no se usa en las consultas |
| Jackson | 3.1.8 | Serialización JSON |
| Hibernate Validator | 9.1.6 | Incluido por `spring-boot-starter-validation`; las reglas de la API se validan en los servicios y `ManejadorErrores` traduce también sus excepciones de restricción |
| Lombok | 1.18.48 | Reducción de código repetitivo (dependencia opcional, solo en compilación) |
| Maven Wrapper | 3.10 | Compilación y pruebas |
| JUnit Jupiter | 6.1.3 | Pruebas unitarias y de controlador |
| Mockito | 5.24.0 | Dobles de prueba |
| AssertJ | 3.27.7 | Aserciones |
| reactor-test | 3.9.0 | `StepVerifier` para probar flujos reactivos |
| `spring-security-test` | 7.2.0 | `mockJwt()` en las pruebas de seguridad |
| `spring-boot-starter-webflux-test` | 4.2.0 | `WebTestClient` y `@WebFluxTest` |

Las versiones son las que fija Spring Boot 4.2.0 en el `pom.xml` (`./mvnw dependency:list`).

## Requisitos

- JDK 21.
- Un proyecto de Supabase con las migraciones de [`infra/supabase/`](../infra/supabase/)
  aplicadas, y sus credenciales en `infra/supabase/.env` (plantilla: `.env.example`).
  Ver [docs/base_de_datos/supabase.md](../docs/base_de_datos/supabase.md).
- El [servicio de GPU](../upsglam_gpu_service/README.md) en ejecución para aplicar filtros.
  Sin él, el resto de las funciones sigue disponible y `GET /api/salud` informa
  `gpu: no_disponible`.
- Para el despliegue: Docker con Compose y, para el servicio de GPU, NVIDIA Container
  Toolkit.

## Arranque local

Desde `upsglam_backend/`, con las variables del archivo `.env` cargadas solo en el proceso
que ejecuta la aplicación:

```bash
set -a; . ../infra/supabase/.env; set +a; ./mvnw spring-boot:run
```

La API queda en `http://localhost:8080/api`. Si el servicio de GPU no está en
`http://localhost:8000`, se define la variable `GPU_URL` antes de arrancar.

Para comprobar que responde:

```bash
curl http://localhost:8080/api/salud
```

## Arranque con Docker Compose

Desde la raíz del repositorio, con la imagen del servicio de GPU construida de antemano:

```bash
docker build -t upsglam-gpu:0.1 upsglam_gpu_service
```
```bash
docker compose -f infra/docker-compose.yml up -d --build
```
```bash
docker compose -f infra/docker-compose.yml ps
```
```bash
docker compose -f infra/docker-compose.yml down
```

El backend queda publicado en el puerto 8080. El detalle de los servicios, las variables de
entorno y el uso desde un teléfono en la red local está en [docs/despliegue.md](docs/despliegue.md).

## Pruebas

Compila, ejecuta las pruebas unitarias y de controlador (no requieren Supabase ni GPU) y
empaqueta:

```bash
./mvnw verify
```

## Estructura

El paquete raíz es `ups.psn.jcr`. Cada recurso tiene su paquete, con un controlador (rutas y
validación de la entrada), un servicio (reglas de negocio), un repositorio (consultas SQL) y
los `dto` de entrada y salida.

```
upsglam_backend/
├── Dockerfile
├── pom.xml
├── docs/                     documentación del backend
└── src/
    ├── main/
    │   ├── java/ups/psn/jcr/
    │   │   ├── config/          seguridad, clientes web, propiedades
    │   │   ├── comun/           errores, paginación por cursor, lectura de archivos
    │   │   ├── perfiles/        perfil propio y ajeno, avatar, disponibilidad de usuario
    │   │   ├── procesamientos/  filtros, procesamientos e historial
    │   │   ├── publicaciones/   publicaciones, Inicio
    │   │   ├── social/          me gusta, comentarios, seguidores
    │   │   ├── eventos/         difusión en tiempo real (SSE)
    │   │   ├── salud/           estado del backend
    │   │   └── integracion/     clientes de Supabase Storage y del servicio de GPU
    │   └── resources/application.yaml
    └── test/                    pruebas unitarias y de controlador
```

## Documentación

| Documento | Contenido |
|---|---|
| [docs/arquitectura.md](docs/arquitectura.md) | Componentes, capas, recorrido de un filtro, eventos, datos y errores |
| [docs/api.md](docs/api.md) | Referencia de todas las rutas |
| [docs/seguridad.md](docs/seguridad.md) | Autenticación, propiedad de los datos, imágenes y secretos |
| [docs/despliegue.md](docs/despliegue.md) | Docker Compose, variables de entorno, salud y red local |
| [Base de datos y Supabase](../docs/base_de_datos/supabase.md) | Modelo relacional, Storage y Auth |
| [Servicio de filtros en GPU](../docs/backend/servicio-gpu.md) | Contrato del servicio que consume el backend |
