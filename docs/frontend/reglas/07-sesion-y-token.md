# Sesión y token

**Estado:** implementado para iniciar sesión, crear la cuenta, cerrar la sesión, redirigir las rutas y renovar el token ante un 401. Leen del backend el perfil propio, Editar perfil (incluido el avatar), el perfil de otras personas, los seguidores, el procesamiento de fotos, el historial, Inicio, las publicaciones, los me gusta y los comentarios, y los cambios de me gusta y comentarios llegan en tiempo real mientras hay sesión. La aplicación ya no usa datos de prueba en memoria.

Supabase crea y renueva el token. El token se guarda cifrado en el teléfono, solo `SesionService` lo lee y solo `ApiService` lo envía.

| Necesidad | Responsable |
|---|---|
| Consultar si hay sesión o quién es el usuario | `SesionService` (`lib/servicios/sesion/`); `usuarioId` es el identificador que usa el backend y `PerfilRepositorio.miId` lo expone a los controladores |
| Iniciar sesión, crear cuenta y cerrar sesión | `SesionService` |
| Iniciar sesión, crear cuenta y cerrar sesión desde una página | Su controlador, mediante `SesionRepositorio` (`lib/repositorios/`) |
| Llamar al backend | Un repositorio, que usa `ApiService` (`lib/servicios/api/`) |
| Acceder al token directamente | No está permitido fuera de los dos servicios |
| Reaccionar al inicio o cierre de sesión | Las rutas redirigen automáticamente; `EventosService` abre y cierra la conexión de eventos |
| Recibir eventos en tiempo real | `EventosService` (`lib/servicios/eventos_service.dart`), que abre la conexión mediante `ApiService.abrirEventos` y no lee el token |

## Almacenamiento
- `supabase_flutter` guarda la sesión por defecto en Shared Preferences y permite reemplazarlo con una implementación propia de `LocalStorage` ([fuente](https://pub.dev/packages/supabase_flutter)).
- La guía de Flutter desaconseja guardar tokens en Shared Preferences porque no cifra los datos ([fuente](https://docs.flutter.dev/app-architecture/design-patterns/key-value-data)).
- Por eso la sesión se guarda con `flutter_secure_storage`, en `lib/servicios/sesion/`, mediante una implementación de `LocalStorage` (`AlmacenSesionSeguro`). El verificador del flujo PKCE usa también el almacén cifrado (`AlmacenVerificadorSeguro`), de modo que Shared Preferences no guarda ningún dato de la sesión.

## Flujo
1. **Arranque:** `main` inicializa Supabase con el token guardado. Como la sesión puede haber caducado, se comprueba y se espera la renovación antes de mostrar la primera pantalla.
2. **Rutas:** sin sesión, se redirige a `/login`; con sesión, se sale de login y registro. Los cambios se detectan con `onAuthStateChange` y avisan al router mediante `RefrescoSesion`. Ninguna página navega por su cuenta al abrir o cerrar la sesión.
3. **Petición:** `ApiService` agrega la cabecera `Authorization: Bearer`.
4. **Respuesta 401:** se renueva el token una vez y se repite la petición una vez. Si la renovación o la repetición fallan, se cierra la sesión. Las rutas públicas del backend se envían sin token y no activan este flujo.
5. **Eventos en tiempo real:** al haber sesión, `EventosService` abre `GET /eventos` con la cabecera `Authorization: Bearer` (misma regla del 401). El backend no cierra la conexión cuando el token caduca; cada reconexión pide un token vigente. Ver [tiempo real](08-datos-y-cache.md#tiempo-real).
6. **Cierre de sesión:** se borra el token, se cierra la conexión de eventos y las rutas llevan a login. Lo mismo ocurre cuando la sesión se cierra por un 401 que no se pudo renovar. `PerfilRepositorio` borra el perfil propio que recordaba en memoria ([08](08-datos-y-cache.md#caché-del-perfil-propio)). **No implementado:** el caché en disco, que no existe; el resto de los datos se recuerdan solo mientras vive cada pantalla.

## Restricciones
- No se guarda la contraseña. El token no se guarda en Shared Preferences, en el caché, en modelos ni en registros.
- La aplicación no incluye la clave `service_role` ni ningún otro secreto. La clave pública (anon) sí puede incluirse.
- Ninguna página ni controlador importa Supabase.

## Direcciones del entorno
La dirección de la API, la URL de Supabase y la clave pública se definen al compilar la aplicación con `--dart-define` ([fuente](https://dart.dev/guides/environment-declarations)) y se leen únicamente en `lib/config/`.

Para ejecutar la aplicación en el emulador de Android, donde el equipo anfitrión es `10.0.2.2`:

```
flutter run \
  --dart-define=API_URL=http://10.0.2.2:8080/api \
  --dart-define=SUPABASE_URL=<url del proyecto> \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<clave publicable>
```

También puede usarse `--dart-define-from-file` con un archivo JSON que no se versione. Si falta alguna variable, la aplicación se detiene al arrancar y nombra las que faltan. Las compilaciones de desarrollo y de perfil permiten `http`; la de publicación solo lo permite hacia el host de `API_URL`, como se describe a continuación.

## APK de publicación para la red local
Un backend que responde por `http` en la red local solo puede usarse desde la compilación de publicación (`flutter build apk --release`) si la aplicación admite ese tráfico sin cifrar. La regla es estricta: se permite `http` únicamente hacia el host de `API_URL`, el que se define al construir, y cualquier otro destino exige `https`.

La aplicación impone la regla por sí misma, porque `dart:io`, que abre todas las conexiones de la aplicación (API, eventos en tiempo real e imágenes), no consulta la configuración de seguridad de red de Android:

- **Código (`lib/config/`):** `PoliticaTrafico` decide si una dirección está permitida: `https` siempre; `http` solo si `API_URL` usa `http` y el host coincide exactamente (sin subdominios, sin distinguir mayúsculas y sin distinguir puertos). Con `API_URL` vacía, inválida o con `https`, ningún `http` queda permitido. `RestriccionHttp`, instalada en `main` antes de crear clientes, aplica esa política a todos los clientes HTTP y rechaza la conexión con un `SocketException` antes de abrir el socket. Solo está activa en la compilación de publicación; en desarrollo y en perfil no se restringe nada.
- **Configuración de Android:** la compilación de publicación también genera `res/xml/network_security_config.xml` (`android/app/build.gradle.kts`, enlazada desde `android/app/src/release/AndroidManifest.xml`) con la misma regla: sin tráfico sin cifrar, salvo el host de `API_URL` cuando usa `http`. Esa configuración solo rige para los componentes nativos de la plataforma, no para las conexiones de `dart:io`, y no distingue puertos.

Como la regla depende de `API_URL`, el APK solo sirve para el servidor con cuya dirección se construyó: si la dirección cambia, hay que construirlo de nuevo. Las direcciones de Supabase y de sus imágenes usan `https`.

Construcción, con la dirección del servidor en la red local (por ejemplo `192.168.1.50`, la IP del equipo donde corre el backend):

```
flutter build apk --release \
  --dart-define=API_URL=http://192.168.1.50:8080/api \
  --dart-define=SUPABASE_URL=<url del proyecto> \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<clave publicable>
```

El archivo resultante es `build/app/outputs/flutter-apk/app-release.apk`. Solo contiene la clave publicable; la clave secreta de Supabase no entra en la aplicación.

Instalación en un teléfono o emulador con depuración USB activada:

```
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

El teléfono debe estar en la misma red que el servidor, y el servidor debe aceptar conexiones por el puerto 8080 desde esa red (cortafuegos del equipo). Un emulador de Android alcanza el equipo anfitrión por `10.0.2.2` o por su IP de la red local; el APK solo admite la que se usó en `API_URL` al construirlo.

### Firma
El APK de publicación se firma con la clave de depuración, suficiente para instalarlo en los dispositivos de la demostración. Para firmarlo con un almacén propio se crea `android/key.properties`, que git ignora, con las claves `storeFile` (ruta relativa a `android/`), `storePassword`, `keyAlias` y `keyPassword`. Si el archivo existe, la compilación lo usa.

**Pendiente de definición:** el uso de `https` en el servidor, que haría innecesario el permiso para `http`, queda como mejora futura.

**Pendiente de definición:** el enunciado pide "Configuración de la URL de la API para facilitar la ejecución en distintos entornos". El equipo optó por definirla al compilar; falta confirmarlo con el docente.
