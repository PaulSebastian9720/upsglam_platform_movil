# UPSGlam Móvil

Aplicación móvil de UPSGlam, la red social de fotografías de la UPS con filtros calculados
en GPU. Permite tomar o elegir una foto, aplicarle un filtro con el nivel que se prefiera,
publicarla y seguir lo que hacen las demás personas, con me gusta y comentarios que se
actualizan en tiempo real. Solo se comunica con el [backend](../upsglam_backend/README.md):
nunca con el servicio de GPU ni con la base de datos.

![Flutter](https://img.shields.io/badge/Flutter-3.41-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.11-0175C2?logo=dart&logoColor=white)
![Android](https://img.shields.io/badge/Android-3DDC84?logo=android&logoColor=white)
![iOS](https://img.shields.io/badge/iOS-000000?logo=apple&logoColor=white)
![Supabase](https://img.shields.io/badge/Supabase-Auth-3FCF8E?logo=supabase&logoColor=white)
![go_router](https://img.shields.io/badge/go__router-17.5-02569B?logo=flutter&logoColor=white)
![Provider](https://img.shields.io/badge/provider-6.1-02569B?logo=flutter&logoColor=white)

<table>
  <tr>
    <td align="center" width="33%"><img src="../docs/readme/inicio.webp" alt="Pantalla de Inicio con una publicación filtrada" width="220"></td>
    <td align="center" width="33%"><img src="../docs/readme/editar.webp" alt="Pantalla Editar con la fila de filtros" width="220"></td>
    <td align="center" width="33%"><img src="../docs/readme/ficha.webp" alt="Ficha técnica de GPU de un filtro" width="220"></td>
  </tr>
  <tr>
    <td align="center"><b>Inicio</b></td>
    <td align="center"><b>Editar</b></td>
    <td align="center"><b>Ficha técnica</b></td>
  </tr>
</table>

## Pantallas

| Pantalla | Qué hace |
|---|---|
| Inicio de sesión y registro | Entrada con correo y contraseña y creación de cuenta con nombre y usuario; el usuario se comprueba en el servidor |
| Inicio | Cronología de publicaciones con paginación, zoom sobre la imagen, me gusta, comentarios y seguir |
| Cámara | Cámara del teléfono o galería, con permisos y optimización de la foto antes de enviarla |
| Editar | Vista previa de la foto con la fila de filtros; cada filtro abre sus niveles con una miniatura de ejemplo |
| Publicar | Descripción y publicación del resultado, o guardado en la galería |
| Comentarios | Hoja inferior con la lista paginada y el campo para comentar |
| Perfil | Datos propios, cuadrícula de publicaciones y pestaña Historial |
| Página de la foto | Los filtros aplicados a una foto y, para cada uno, su ficha técnica de GPU |
| Perfil de otra persona y seguidores | Cuadrícula, seguir y dejar de seguir, y lista de seguidores |
| Editar perfil y mis publicaciones | Nombre, descripción, avatar y edición o eliminación de las publicaciones propias |
| Configuración | Tema claro u oscuro y cierre de sesión |

## Funciones

- **Sesión segura.** Supabase Auth crea y renueva el token, que se guarda cifrado en el
  teléfono. Solo un servicio lo lee y solo otro lo envía; ante un 401 se renueva una vez y,
  si no es posible, se cierra la sesión.
- **Filtros en GPU con niveles.** Media, nitidez, Laplaciano, Cromática, relieve y UPS. La app
  nunca muestra términos técnicos al elegir: cada nivel es una palabra y una miniatura.
- **Tiempo real.** Una conexión SSE con el backend actualiza me gusta y comentarios sin
  recargar, y se cierra sola al terminar la sesión.
- **Historial por foto** con la ficha técnica de GPU de cada filtro: reparto en bloques e
  hilos, tiempo de cada kernel y desglose del tiempo total.
- **Listas paginadas por cursor** en Inicio, perfiles, comentarios, historial y seguidores,
  sin volver a pedir lo ya cargado.
- **Imágenes ágiles.** Marcos que respetan la proporción de cada foto, zoom con pellizco,
  caché por la clave estable de cada imagen y miniaturas en WebP.
- **Tema claro y oscuro**, con los colores y medidas definidos en un solo lugar.

## Tecnologías y bibliotecas

| Tecnología | Versión | Para qué |
|---|---|---|
| Flutter | 3.41 | Interfaz de la aplicación para Android e iOS |
| Dart | 3.11 | Lenguaje |
| [`go_router`](https://pub.dev/packages/go_router) | 17.5.0 | Navegación y redirección según la sesión |
| [`provider`](https://pub.dev/packages/provider) | 6.1.5+1 | Controladores de las páginas |
| [`supabase_flutter`](https://pub.dev/packages/supabase_flutter) | 2.18.3 | Inicio de sesión, registro y renovación del token |
| [`flutter_secure_storage`](https://pub.dev/packages/flutter_secure_storage) | 11.2.0 | Almacenamiento cifrado de la sesión |
| [`http`](https://pub.dev/packages/http) | 1.6.0 | Cliente de la API y de los eventos en tiempo real |
| [`camera`](https://pub.dev/packages/camera) | 0.12.0+2 | Cámara del teléfono |
| [`camera_android_camerax`](https://pub.dev/packages/camera_android_camerax) | 0.7.1+2 | Implementación de la cámara en Android, con CameraX fijado a la versión 1.5.3 |
| [`image_picker`](https://pub.dev/packages/image_picker) | 1.2.4 | Elegir fotos de la galería |
| [`permission_handler`](https://pub.dev/packages/permission_handler) | 12.0.3 | Permisos de cámara y galería |
| [`flutter_image_compress`](https://pub.dev/packages/flutter_image_compress) | 2.5.1 | Optimización de las fotos antes de enviarlas |
| [`gal`](https://pub.dev/packages/gal) | 3.0.1 | Guardado de fotos en la galería |
| [`infinite_scroll_pagination`](https://pub.dev/packages/infinite_scroll_pagination) | 5.2.0 | Listas paginadas |
| [`shared_preferences`](https://pub.dev/packages/shared_preferences) | 2.5.6 | Preferencias no sensibles, como el tema |
| [`flutter_svg`](https://pub.dev/packages/flutter_svg) | 2.3.4 | Logos e iconos |
| [`cupertino_icons`](https://pub.dev/packages/cupertino_icons) | 1.0.9 | Iconos de la plataforma |
| [`flutter_lints`](https://pub.dev/packages/flutter_lints) | 6.0.0 | Reglas de análisis estático (solo desarrollo) |

Las versiones son las resueltas en [`pubspec.lock`](pubspec.lock). Las fuentes son
Bricolage Grotesque y Figtree.

## Estructura

La arquitectura sigue la guía oficial de Flutter: una capa de interfaz (página y
controlador) y una capa de datos (repositorio y servicio). Los nombres están en español y
cada archivo contiene una sola clase pública.

```
upsglam_movil/
├── assets/                  logos, iconos, fuentes e imágenes de filtros y niveles
├── test/                    pruebas de modelos, repositorios, controladores y páginas
└── lib/
    ├── main.dart            arranque
    ├── app.dart             MaterialApp, tema y proveedores
    ├── config/              entorno (direcciones y claves públicas) y política de tráfico http
    ├── tema/                colores, medidas y estilos de texto; modo claro u oscuro
    ├── rutas/               navegación y redirección según la sesión
    ├── modelos/             perfil, publicación, comentario, filtro, procesamiento, métricas...
    ├── servicios/           API, sesión, eventos en tiempo real, cámara, galería, imagen
    ├── repositorios/        un repositorio por dato: sesión, publicaciones, perfil, procesamiento...
    ├── componentes/         piezas reutilizables: alertas, botones, campos, tarjetas, visor de imagen
    ├── paginas/<pagina>/    la página, su controlador y sus piezas propias
    └── utilidades/          validadores y formatos
```

Las páginas no llaman a Supabase ni a la API: lo hacen a través de su controlador y de un
repositorio. El detalle de cada capa está en
[docs/frontend/reglas/02-estructura.md](../docs/frontend/reglas/02-estructura.md).

## Requisitos

- Flutter 3.41 con Dart 3.11 y el SDK de Android (o de iOS en macOS).
- El [backend](../upsglam_backend/README.md) en ejecución y accesible desde el dispositivo.
- Un proyecto de Supabase: la aplicación necesita su URL y su clave publicable. Nunca debe
  incluirse la clave secreta.

## Ejecución

Las direcciones y claves se definen al compilar con `--dart-define`. Son tres variables y
la aplicación se detiene al arrancar si falta alguna:

| Variable | Contenido |
|---|---|
| `API_URL` | Dirección base del backend, incluido `/api` |
| `SUPABASE_URL` | URL del proyecto de Supabase |
| `SUPABASE_PUBLISHABLE_KEY` | Clave publicable (pública) del proyecto |

```bash
flutter pub get
```

### Emulador de Android

En el emulador, el equipo anfitrión es `10.0.2.2`:

```bash
flutter run \
  --dart-define=API_URL=http://10.0.2.2:8080/api \
  --dart-define=SUPABASE_URL=<url del proyecto> \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<clave publicable>
```

### Teléfono por la red local

El teléfono y el equipo donde corre el backend deben estar en la misma red, y el equipo
debe aceptar conexiones por el puerto 8080. `API_URL` usa la IP del equipo:

```bash
flutter run \
  --dart-define=API_URL=http://<ip del equipo>:8080/api \
  --dart-define=SUPABASE_URL=<url del proyecto> \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<clave publicable>
```

También puede usarse `--dart-define-from-file` con un archivo que no se versione, en vez de
repetir las tres variables en cada comando. La plantilla es `.env.example`: se copia a `.env`
(ignorado por git) y se rellena con `API_URL` y los mismos `SUPABASE_URL` /
`SUPABASE_PUBLISHABLE_KEY` públicos de `../infra/supabase/.env`.

```bash
flutter run --dart-define-from-file=.env
```

## APK de publicación

Para instalar la aplicación en los dispositivos de una demostración se construye el APK de
publicación con la dirección del servidor en la red local:

```bash
flutter build apk --release \
  --dart-define=API_URL=http://<ip del equipo>:8080/api \
  --dart-define=SUPABASE_URL=<url del proyecto> \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<clave publicable>
```

El archivo resultante es `build/app/outputs/flutter-apk/app-release.apk`, y se instala con
`adb install -r`. Dos particularidades:

- En esta compilación, `http` solo se permite hacia el host de `API_URL`; cualquier otro
  destino exige `https`. Por eso el APK sirve únicamente para el servidor con cuya
  dirección se construyó: si la IP cambia, hay que construirlo de nuevo.
- Se firma con la clave de depuración, suficiente para la demostración. Para usar un
  almacén propio se crea `android/key.properties`, que git ignora.

La explicación completa está en
[docs/frontend/reglas/07-sesion-y-token.md](../docs/frontend/reglas/07-sesion-y-token.md#apk-de-publicación-para-la-red-local).

## Pruebas

Análisis estático y pruebas, que no requieren emulador, backend ni Supabase:

```bash
flutter analyze
```
```bash
flutter test
```

Las pruebas usan dobles de prueba para los repositorios, la sesión y las fotos, y cubren
los modelos, los repositorios, los controladores y las páginas principales.

## Documentación

Las normas de diseño y desarrollo de la aplicación están en
[docs/frontend/reglas/](../docs/frontend/reglas/README.md): tema, estructura, componentes,
menú inferior, alertas, formularios, sesión y token, datos y caché, imágenes, iconos y
cámara. El contrato con el servidor está en
[upsglam_backend/docs/api.md](../upsglam_backend/docs/api.md).
