# Sesión y token

**Estado:** implementado para iniciar sesión, crear la cuenta, cerrar la sesión, redirigir las rutas y renovar el token ante un 401. Leen del backend el perfil propio, Editar perfil (incluido el avatar), el perfil de otras personas, los seguidores, el procesamiento de fotos y el historial. Inicio, las publicaciones y los comentarios siguen leyendo datos de prueba en memoria hasta que se conecten sus repositorios con el backend.

Supabase crea y renueva el token. El token se guarda cifrado en el teléfono, solo `SesionService` lo lee y solo `ApiService` lo envía.

| Necesidad | Responsable |
|---|---|
| Consultar si hay sesión o quién es el usuario | `SesionService` (`lib/servicios/sesion/`); `usuarioId` es el identificador que usa el backend y `PerfilRepositorio.miId` lo expone a los controladores |
| Iniciar sesión, crear cuenta y cerrar sesión | `SesionService` |
| Iniciar sesión, crear cuenta y cerrar sesión desde una página | Su controlador, mediante `SesionRepositorio` (`lib/repositorios/`) |
| Llamar al backend | Un repositorio, que usa `ApiService` (`lib/servicios/api/`) |
| Acceder al token directamente | No está permitido fuera de los dos servicios |
| Reaccionar al inicio o cierre de sesión | Las rutas redirigen automáticamente |

## Almacenamiento
- `supabase_flutter` guarda la sesión por defecto en Shared Preferences y permite reemplazarlo con una implementación propia de `LocalStorage` ([fuente](https://pub.dev/packages/supabase_flutter)).
- La guía de Flutter desaconseja guardar tokens en Shared Preferences porque no cifra los datos ([fuente](https://docs.flutter.dev/app-architecture/design-patterns/key-value-data)).
- Por eso la sesión se guarda con `flutter_secure_storage`, en `lib/servicios/sesion/`, mediante una implementación de `LocalStorage` (`AlmacenSesionSeguro`). El verificador del flujo PKCE usa también el almacén cifrado (`AlmacenVerificadorSeguro`), de modo que Shared Preferences no guarda ningún dato de la sesión.

## Flujo
1. **Arranque:** `main` inicializa Supabase con el token guardado. Como la sesión puede haber caducado, se comprueba y se espera la renovación antes de mostrar la primera pantalla.
2. **Rutas:** sin sesión, se redirige a `/login`; con sesión, se sale de login y registro. Los cambios se detectan con `onAuthStateChange` y avisan al router mediante `RefrescoSesion`. Ninguna página navega por su cuenta al abrir o cerrar la sesión.
3. **Petición:** `ApiService` agrega la cabecera `Authorization: Bearer`.
4. **Respuesta 401:** se renueva el token una vez y se repite la petición una vez. Si la renovación o la repetición fallan, se cierra la sesión. Las rutas públicas del backend se envían sin token y no activan este flujo.
5. **Cierre de sesión:** se borra el token y las rutas llevan a login. **No implementado:** borrar el caché y el estado de los repositorios, porque aún no existen.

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

También puede usarse `--dart-define-from-file` con un archivo JSON que no se versione. Si falta alguna variable, la aplicación se detiene al arrancar y nombra las que faltan. Las compilaciones de desarrollo y de perfil permiten `http`; la de producción exige `https`.

**Pendiente de definición:** el enunciado pide "Configuración de la URL de la API para facilitar la ejecución en distintos entornos". El equipo optó por definirla al compilar; falta confirmarlo con el docente.
