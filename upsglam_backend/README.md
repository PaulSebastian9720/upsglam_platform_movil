# UPSGlam Backend

API REST de UPSGlam, escrita en Java 21 con Spring Boot 4.2 y Spring WebFlux. La aplicación
móvil la usa para:

- leer y editar perfiles, publicaciones, comentarios y seguidores, guardados en PostgreSQL
  (Supabase);
- guardar las imágenes en Supabase Storage;
- aplicar los filtros de imagen a través del servicio de GPU;
- recibir en tiempo real (SSE) los me gusta, los comentarios y las publicaciones nuevas.

La app solo habla con este backend. El backend es el único componente que usa la clave
secreta de Supabase y el único que llama al servicio de GPU.

```mermaid
flowchart LR
    App["Aplicación móvil"] -->|"HTTP + JWT"| API["Backend<br/>(Spring WebFlux)"]
    API -->|"R2DBC"| DB[("PostgreSQL<br/>(Supabase)")]
    API -->|"HTTPS"| St["Supabase Storage"]
    API -->|"HTTP"| GPU["Servicio de GPU"]
    API -.->|"claves públicas (JWKS)"| Auth["Supabase Auth"]
```

## Requisitos

| Requisito | Detalle |
|---|---|
| JDK 21 | `java -version` debe mostrar la versión 21. El `pom.xml` fija `java.version` en 21 |
| Maven | No hace falta instalarlo. El proyecto incluye el Maven Wrapper (`mvnw` y `mvnw.cmd`), que usa Maven 3.10.2 |
| Proyecto de Supabase | Solo para ejecutar con datos reales. Migraciones en [`../infra/supabase/migrations`](../infra/supabase/migrations) y credenciales en `../infra/supabase/.env`; la plantilla es `.env.example`. Ver [Base de datos y Supabase](../docs/base_de_datos/supabase.md) |
| Servicio de GPU | Opcional en local. Sin él, `GET /api/salud` informa `gpu: no_disponible` y aplicar un filtro responde `503`. Ver [servicio de GPU](../upsglam_gpu_service/README.md) |
| Docker | Solo para el despliegue. Ver [configuración y despliegue](../docs/backend/configuracion.md) |

En Git Bash se usa `./mvnw`. En PowerShell o el símbolo del sistema, `.\mvnw.cmd`.

## Compilar

```bash
./mvnw compile
```

Las clases quedan en `target/classes/`.

## Ejecutar en local

La aplicación necesita las variables de configuración. Las de base de datos, Storage y
validación de tokens no tienen valor por defecto, así que sin ellas no arranca. La lista
completa, con su propósito, está en [docs/backend/configuracion.md](../docs/backend/configuracion.md).

Con Git Bash, desde `upsglam_backend/`:

```bash
set -a; . ../infra/supabase/.env; set +a
./mvnw spring-boot:run
```

`set -a` exporta las variables que define el archivo solo al proceso que se ejecuta a
continuación. El archivo se lee con el shell, así que cada línea debe tener la forma
`CLAVE=valor`; un valor con espacios o con caracteres especiales debe ir entre comillas simples.

En PowerShell, las variables se definen una por una antes de ejecutar el wrapper:

```powershell
$env:DB_R2DBC_URL = '...'
.\mvnw.cmd spring-boot:run
```

La API queda en `http://localhost:8080/api`. Para comprobar que responde:

```bash
curl http://localhost:8080/api/salud
```

Si el servicio de GPU no está en `http://localhost:8000`, se define `GPU_URL` antes de
arrancar. El puerto se cambia con `PUERTO`.

## Pruebas

```bash
./mvnw verify
```

Este comando compila, ejecuta todas las pruebas y empaqueta el JAR en
`target/upsglam_backend-0.0.1-SNAPSHOT.jar`. Las pruebas no necesitan Supabase ni el servicio
de GPU:

- [`src/test/resources/application.properties`](src/test/resources/application.properties)
  activa el perfil `test`;
- [`src/test/resources/application-test.yaml`](src/test/resources/application-test.yaml)
  define valores ficticios para la base de datos, el emisor de los tokens y Storage.

Para ejecutar una sola clase de prueba:

```bash
./mvnw test -Dtest=CursorTest
```

El enfoque de cada tipo de prueba está en [desarrollo.md](../docs/backend/desarrollo.md).

## Estructura del código

El paquete raíz es `ups.psn.jcr`, en [`src/main/java/ups/psn/jcr/`](src/main/java/ups/psn/jcr/).
Los recursos de la API están cada uno en su paquete. Dentro de cada uno, el controlador
define las rutas, el servicio aplica la lógica, el repositorio ejecuta el SQL y `dto/`
contiene las peticiones y respuestas.

**`UpsglamBackendApplication.java`**. Punto de entrada. La anotación `@SpringBootApplication`
está en el paquete raíz, así que Spring explora todos los subpaquetes.

**[`config/`](src/main/java/ups/psn/jcr/config/)**. Configuración de Spring: la cadena de
seguridad y el validador del token, los clientes `WebClient` de Storage y de la GPU, el
catálogo de filtros, Jackson y las propiedades `upsglam.*`, que son `record` con
`@ConfigurationProperties`.

**[`comun/`](src/main/java/ups/psn/jcr/comun/)**. Piezas que usan varios recursos:
`ErrorApi` y `ManejadorErrores` para los errores, la paginación por cursor (`Paginacion`,
`Cursor`, `Pagina`), `Subidas` para leer archivos `multipart` en memoria, `FormatoImagen`
para reconocer JPEG, PNG y WEBP por sus primeros bytes, e `Identificadores` para los UUID
de las rutas.

**[`perfiles/`](src/main/java/ups/psn/jcr/perfiles/)**. Perfil propio y ajeno, edición del
nombre y la descripción, avatar y la consulta pública de disponibilidad de un nombre de
usuario.

**[`publicaciones/`](src/main/java/ups/psn/jcr/publicaciones/)**. Crear una publicación a
partir de un procesamiento, las listas de publicaciones (inicio y por usuario), y la edición
y eliminación de las propias.

**[`procesamientos/`](src/main/java/ups/psn/jcr/procesamientos/)**. Catálogo de filtros y
validación de sus parámetros, el flujo completo de aplicar un filtro (`ProcesamientosService`
coordina la base, Storage y la GPU), las métricas y el historial.

**[`social/`](src/main/java/ups/psn/jcr/social/)**. Me gusta, comentarios y seguidores.
Al cambiar algo, llama una sola vez a `EmisorEventosSociales`. La implementación por defecto
descarta los eventos; `eventos/` la reemplaza.

**[`eventos/`](src/main/java/ups/psn/jcr/eventos/)**. Difusión en tiempo real por SSE. Un
emisor en memoria recibe los cambios y `EventosService` arma el flujo de cada conexión,
con los eventos que puede ver el usuario.

**[`salud/`](src/main/java/ups/psn/jcr/salud/)**. `GET /api/salud`. Consulta la base de
datos y el servicio de GPU a la vez; si la base no responde, la respuesta es `503`.

**[`integracion/`](src/main/java/ups/psn/jcr/integracion/)**. Clientes de los servicios
externos. `ClienteStorage` es el único lugar donde se usa la clave secreta de Supabase;
`ClienteGpu` traduce las respuestas y las fallas del servicio de GPU.

**[`src/test/java/ups/psn/jcr/`](src/test/java/ups/psn/jcr/)**. Tiene los mismos paquetes
que `src/main`, con las pruebas de cada uno. Los detalles de cada tipo de prueba están en
[desarrollo.md](../docs/backend/desarrollo.md).

## Documentación

| Documento | Contenido |
|---|---|
| [desarrollo.md](../docs/backend/desarrollo.md) | Compilar, ejecutar, probar y organizar el código |
| [configuracion.md](../docs/backend/configuracion.md) | Variables de entorno, Docker Compose y ejecución |
| [arquitectura.md](../docs/backend/arquitectura.md) | Descripción del sistema, flujo de procesamiento y concurrencia |
| [api.md](../docs/backend/api.md) | Referencia de la API |
| [seguridad.md](../docs/backend/seguridad.md) | Validación del token y propiedad de los datos |
| [servicio-gpu.md](../docs/backend/servicio-gpu.md) | Contrato del servicio de GPU que consume el backend |
