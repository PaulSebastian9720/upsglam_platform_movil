# Datos, paginación y caché

**Estado:** los perfiles, el avatar, los seguidores, el procesamiento de fotos, el historial, las publicaciones, los me gusta y los comentarios se leen y se escriben en el backend, con paginación por cursor mediante `ListaPaginada` en todas las listas. Los me gusta y los comentarios de otras personas se reciben en tiempo real por eventos del servidor (SSE), y Inicio avisa de las publicaciones nuevas de otras personas con una pastilla. El caché en el teléfono (disco) no está implementado; mientras tanto, la clave de cada imagen se usa en el caché de imágenes en memoria de Flutter, la edición de una foto recuerda en memoria los filtros que ya aplicó ([caché de la edición](#caché-de-la-edición)) y el perfil propio se recuerda en memoria mientras dura la sesión ([caché del perfil propio](#caché-del-perfil-propio)). El historial se muestra agrupado por foto y la página de cada foto trae la ficha técnica de GPU de sus filtros ([Historial por foto](#historial-por-foto)).

## Carga dinámica
- Primero se muestra lo guardado y después se actualiza con la red. El repositorio es el único que decide de dónde salen los datos ([patrón oficial](https://docs.flutter.dev/app-architecture/design-patterns/offline-first)).
- Las listas se construyen a medida que se muestran, con constructores perezosos ([fuente](https://docs.flutter.dev/cookbook/lists/long-lists)).
- El gesto de deslizar hacia abajo para actualizar se usa solo en Inicio ([Publicaciones nuevas en Inicio](#publicaciones-nuevas-en-inicio)). Ninguna otra pantalla lo ofrece: se recargan al volver de otra que pudo cambiar sus datos, o cuando el repositorio notifica un cambio (publicar, editar o eliminar).
- Los cambios propios, como dar me gusta o cambiar la privacidad, se reflejan de inmediato y se revierten si el servidor responde con error. Mientras un me gusta está en camino, otro toque sobre la misma publicación no envía nada. Al responder el servidor, el total queda como lo cuenta el servidor.

## Paginación
La paginación es por cursor y no por número de página, para que una publicación nueva no provoque elementos repetidos ni omitidos mientras se recorre la lista. El orden es por fecha y luego por id, de forma descendente.

Petición: `GET /publicaciones?limite=10&cursor=<cursor>`. La primera petición se envía sin cursor.

Todas las listas usan la misma forma de respuesta:
```json
{
  "elementos": [],
  "siguienteCursor": "texto opaco o null",
  "hayMas": true
}
```
El cursor es opaco: la aplicación lo guarda y lo devuelve sin interpretarlo.

Las rutas y los campos coinciden con el [contrato del backend](../../backend/api.md). El cursor viaja en el parámetro `cursor` y el tamaño de página, en `limite`; el backend admite de 1 a 50 elementos.

| Lista | Ruta | Límite | Al final |
|---|---|---|---|
| Inicio | `/publicaciones` | 10 | Pide la siguiente página a 3 elementos del final |
| Publicaciones de un usuario | `/usuarios/{id}/publicaciones` | 18 | Cuadrícula de 3 |
| Comentarios | `/publicaciones/{id}/comentarios` | 20 | Más antiguos arriba |
| Historial (por foto) | `/historial/fotos` | 10 | Solo el del usuario; una fila por foto |
| Seguidores | `/usuarios/{id}/seguidores` | 20 | Solo los del usuario |
| Seguidos | `/yo/seguidos` | 20 | Solo los del usuario; sin pantalla propia, se recorre completa para saber a quién se sigue |

**Reglas de las listas**
- No se pide una página si ya hay otra en curso o si `hayMas` es falso.
- Los elementos repetidos se descartan por id.
- Si una página falla, se conserva lo cargado y se ofrece reintentar esa página.
- Actualizar reemplaza la primera página y descarta los cursores.
- `ControlListaPaginada.recargar` devuelve un futuro que termina cuando la primera página llega o falla, y también si la lista se cierra o se vuelve a recargar antes. Quien necesita saber cuándo terminó, como el indicador de recarga de Inicio, lo espera; los demás lo ignoran.
- Se usa la biblioteca `infinite_scroll_pagination` ([fuente](https://pub.dev/documentation/infinite_scroll_pagination/latest/)), que no impone una estrategia y admite cursores. Las páginas la usan a través del componente `ListaPaginada`, nunca directamente.

**`ListaPaginada`** (`componentes/lista_paginada.dart`)
- Recibe una función que pide la página siguiente a un cursor (nulo en la primera) y devuelve una `Pagina` (`modelos/pagina.dart`: `elementos`, `siguienteCursor` y `hayMas`), el id de cada elemento y los widgets de cada estado: cargando, vacía, fallo y fila.
- Pide la página que sigue a 3 elementos del final y no pide ninguna mientras otra esté en curso.
- Descarta por id los elementos ya mostrados. Si una página solo trae elementos repetidos, pide la siguiente en la misma operación. Un cursor igual al que se acaba de usar se trata como el final de la lista.
- Si falla la primera página, muestra el estado de fallo con la acción de reintentar; si falla una posterior, conserva lo cargado y muestra "Reintentar" al final.
- Los cambios que una pantalla hace sobre un elemento, como seguir o dejar de seguir, los guarda su controlador y se aplican al construir cada fila; la lista no se vuelve a pedir.
- Una lista se vuelve a pedir desde el principio con su `ControlListaPaginada`: descarta lo cargado y los cursores, y una página que llega tarde se ignora. Con `enSliver` se coloca dentro de un `CustomScrollView`, como el Historial en la pestaña del perfil. Con `cuadricula` los elementos se reparten en una cuadrícula (la de 3 columnas de las publicaciones) y los avisos de página nueva ocupan todo el ancho, debajo de las celdas.

## Esquemas
Los modelos están en `lib/modelos/`, uno por archivo. Las fechas van en ISO 8601 UTC y los ids como texto.

```json
{ "publicacion": {
  "id": "", "autor": { "id": "", "usuario": "", "avatarUrl": null },
  "imagenUrl": "", "imagenClave": "", "filtro": "ups", "texto": "",
  "meGusta": 0, "meGustaMio": false, "comentarios": 0,
  "privada": false, "creada": "2026-11-25T15:04:05Z" } }
```
```json
{ "comentario": { "id": "", "autor": {}, "texto": "", "creado": "" } }
```
```json
{ "procesamiento": {
  "id": "", "filtro": "media", "parametros": { "nivel": "medio" },
  "estado": "aplicando | lista | fallo",
  "originalUrl": "", "originalClave": "", "resultadoUrl": null, "resultadoClave": null,
  "creado": "", "publicacionId": null } }
```
`publicacionId` es el identificador de la publicación creada a partir del procesamiento, y `null` mientras no se publique; con él la aplicación decide entre Publicar y Ver publicación. Un procesamiento en `fallo` incluye además `error`, el código del fallo.
```json
{ "perfil": { "id": "", "usuario": "", "nombre": "", "correo": "solo el propio", "descripcion": "", "avatarUrl": null,
  "publicaciones": 0, "meGusta": 0, "seguidores": 0, "loSigo": false } }
```
En el perfil, `usuario` es único y no se puede cambiar. `correo` solo se incluye en el perfil propio y tampoco se puede cambiar. `nombre` (completo) y `descripcion` son editables. `avatarUrl` es nulo mientras la persona no haya subido una foto. El modelo `Perfil` lo expone como `avatar`.

**Avatar.** Se elige de la galería con la misma cadena que las fotos, con una optimización más reducida (regla [11](11-camara.md#optimización)) y se muestra en una vista previa recortada en círculo (regla [05](05-alertas.md#confirmaciones)); solo si la persona elige Usar foto se envía como `multipart/form-data` en la parte `imagen` a `PUT /yo/avatar` mediante `ApiService.subir`. Con Cancelar no se sube nada y se borra la copia temporal. El backend admite hasta 2 MB y la foto ya sale reducida para no superarlo; si aun así responde 413, se muestra la alerta `fotoMuyGrande`; si no es una imagen válida, 415 y `archivoNoValido`. Sin conexión se ofrece reintentar con la misma foto, sin volver a elegirla. Al terminar, la copia temporal se borra.

## Publicaciones, me gusta y comentarios
`PublicacionesRepositorio` y `ComentariosRepositorio` son la única fuente de estos datos; los errores llegan como `FalloApi`.
- **Publicar.** `POST /publicaciones` recibe `procesamientoId`, `texto` y `privada` (falso: la pantalla Publicar no tiene el interruptor). La foto no se vuelve a subir: el servidor publica el resultado del procesamiento. Solo se puede publicar una foto con un filtro aplicado por el servidor; con «Original» no existe procesamiento, de modo que Publicar en Editar permanece inactivo hasta que haya un filtro aplicado. Si la foto ya estaba publicada (409 `ya_publicado`), se avisa «Esta foto ya está publicada»; sin conexión se ofrece reintentar con la misma foto y el mismo texto; en otro caso, «No se pudo publicar». Al publicar, Inicio y el perfil vuelven a pedir su lista.
- **Inicio.** `GET /publicaciones`, 10 por página. Solo trae las públicas, también para su autor; las privadas se ven en el perfil propio.
- **Perfil propio, perfil de otra persona y Mis publicaciones.** `GET /usuarios/{id}/publicaciones`, 18 por página, en una cuadrícula de 3 columnas. Las privadas solo aparecen en las de la propia cuenta.
- **Ver, editar y eliminar.** `GET`, `PATCH` y `DELETE /publicaciones/{id}`. Guardar en Editar publicación envía en una sola petición solo lo que cambió (texto, privacidad o ambos); un texto vacío borra el anterior. Cambiar la privacidad desde la cuadrícula de Mis publicaciones se ve al instante y se deshace si falla. Editar o eliminar vuelve a pedir Inicio, el perfil y Mis publicaciones.
- **Me gusta.** `PUT` y `DELETE /publicaciones/{id}/me-gusta`, idempotentes; responden `meGusta` y `meGustaMio`. El repositorio publica cada me gusta confirmado en `contadores`, y Inicio lo aplica a su tarjeta, de modo que un me gusta dado desde Ver publicación se ve al volver a Inicio sin volver a pedir la lista.
- **Comentarios.** `GET /publicaciones/{id}/comentarios`, 20 por página, del más antiguo al más nuevo; `POST` con `texto` (de 1 a 300 caracteres). Un comentario propio nuevo se muestra al final de la lista, junto al campo de escribir, y si el servidor lo rechaza o no hay conexión, el texto se conserva y se avisa con «No se pudo enviar el comentario» en rojo sobre el campo de escribir, dentro de la hoja (un aviso de la pantalla de atrás quedaría tapado por ella); el aviso desaparece al editar el texto o al enviar de nuevo. La aplicación no ofrece eliminar comentarios: `DELETE /comentarios/{id}` está en el repositorio, pero la pantalla **Pendiente de definición**.
- Las publicaciones traen `imagenClave`, que se usa como clave de caché de la foto igual que en el historial.

## Tiempo real
`GET /eventos` es un flujo de eventos del servidor (`text/event-stream`) que avisa los cambios de me gusta y de comentarios de las publicaciones que la persona puede ver, también los propios, y las publicaciones públicas nuevas de otras personas. Las rutas y los campos son los del [contrato del backend](../../backend/api.md#10-tiempo-real).

`EventosService` (`lib/servicios/eventos_service.dart`) mantiene la conexión mientras hay sesión y la cierra al cerrarla ([07](07-sesion-y-token.md#flujo)); el flujo y el token pasan por `ApiService.abrirEventos`.

| Evento | Datos | Efecto en la aplicación |
|---|---|---|
| `me_gusta` | `publicacionId`, `meGusta` | Cambia el total de la tarjeta en Inicio y en Ver publicación. El evento no dice si el me gusta es mío, así que cada pantalla conserva el suyo |
| `comentario_nuevo` | `publicacionId`, `comentarios`, `comentario` | Cambia el número de comentarios de la tarjeta; si la hoja de esa publicación está abierta, el comentario aparece al final |
| `comentario_eliminado` | `publicacionId`, `comentarios`, `comentarioId` | Cambia el número de comentarios; si la hoja está abierta, el comentario desaparece |
| `publicacion_nueva` | `publicacionId`, `autorId` | Inicio suma un aviso a la pastilla de publicaciones nuevas ([Publicaciones nuevas en Inicio](#publicaciones-nuevas-en-inicio)). Solo se envía de publicaciones públicas y no a su autor; aun así, la aplicación ignora el evento cuyo `autorId` es la cuenta con sesión |

- Los repositorios entregan los cambios: `PublicacionesRepositorio.contadores` (me gusta confirmados por el servidor y eventos, con los totales que cambiaron), `PublicacionesRepositorio.nuevas` (publicaciones nuevas de otras personas) y `ComentariosRepositorio.eventos` (comentarios nuevos y eliminados). Los controladores de Inicio, Ver publicación y Comentarios los aplican; ninguna pantalla abre la conexión por su cuenta.
- El número que trae el evento es el total del servidor; la aplicación nunca suma ni resta por su cuenta. Mientras un me gusta propio está en camino, los totales de me gusta que lleguen sobre esa publicación se ignoran, porque el de la respuesta es el último.
- Quien comenta también recibe su propio evento. Cada comentario se muestra una sola vez: la hoja descarta por id los que ya mostró por la respuesta de enviar, por el evento o por una página, y un comentario eliminado no vuelve a mostrarse aunque otra página lo traiga. Si, al eliminarse comentarios, no queda ninguno visible, la hoja vuelve a mostrar «Aún no hay comentarios. Escribe el primero.»; y si llega un comentario a una hoja vacía, el aviso se quita y el comentario se ve.
- Un evento desconocido o mal formado se ignora; los demás siguen llegando.
- **Reconexión.** Si la conexión se cierra o falla, se vuelve a abrir con una espera creciente: 1, 2, 4, 8 y 16 segundos, y después 30 como máximo. La espera vuelve a empezar cuando el servidor confirma la conexión (`: conectado`). Una conexión que no recibe nada durante 70 segundos, más del doble del mantenimiento de 25 segundos del servidor, se da por perdida y se reabre. Un 401 se trata como en las demás rutas: se renueva el token una vez y, si no se puede, se cierra la sesión.
- **Datos perdidos.** El servidor no reenvía lo ocurrido mientras no hubo conexión. Cuando la conexión se restablece tras un corte, Inicio vuelve a pedir su lista y descarta el aviso de publicaciones nuevas, Ver publicación vuelve a pedir la publicación y la hoja de comentarios vuelve a pedir la primera página y descarta lo recibido por eventos. La primera conexión de la sesión no recarga nada.

## Publicaciones nuevas en Inicio
Cuando otra persona publica, Inicio no agrega la foto a la lista, para no mover lo que se está viendo: avisa con una pastilla y la persona decide cuándo recargar.

**Cuenta de avisos.** `InicioController` guarda en memoria los ids de las publicaciones nuevas que llegaron por `publicacion_nueva`, sin repetidos. Se ignora el evento de la propia cuenta (`autorId` igual al de la sesión) y el de una publicación que la lista ya trajo; una página cargada quita de los avisos las publicaciones que contiene. Los avisos se acumulan mientras la persona está en otra pestaña o en una pantalla abierta encima, porque el controlador de Inicio sigue vivo en la pestaña; se descartan al recargar, al restablecerse la conexión de tiempo real y al cerrar la sesión, que cierra el controlador. Una cuenta que inicia sesión después empieza sin avisos.

**Pastilla** (`AvisoPublicacionesNuevas`, `lib/paginas/inicio/`). Solo texto, sin icono: «1 publicación nueva» o «N publicaciones nuevas». Va centrada, a 128 dp del borde inferior de la pantalla, sobre el menú, y solo aparece con Inicio a la vista: en otra pestaña no se muestra y reaparece al volver. Mide 44 de alto, con radio 22 y 20 de relleno a cada lado. Fondo y borde de 1 son los de los campos del tema, el texto va en Figtree 600 de 15 y un anillo de 4 del color del fondo la separa de las fotos; ningún color se escribe en la pantalla.

**Al tocarla**, la lista sube al tope, vuelve a pedir la primera página y la pastilla desaparece.

**Deslizar hacia abajo para recargar** (solo en Inicio). Jalar hacia abajo con la lista en el tope recarga desde la primera página y también quita la pastilla. Se usa `CupertinoSliverRefreshControl` con el desplazamiento con rebote, también en Android, porque sin rebote la lista no cede al jalón. El encabezado de Inicio es un sliver de alto fijo (`SliverPersistentHeader` que se desplaza con la lista) porque el control solo recibe el jalón si lo precede un sliver así. Mientras recarga, la lista baja 72 dp y en ese espacio, entre el encabezado y la lista, aparece `IndicadorRecarga`: un círculo de 44 con el color de los campos, un aro del color del borde y un arco amarillo de un cuarto de vuelta que gira una vuelta cada 0,9 s. El círculo se mantiene al menos 2 s desde que se suelta el jalón, o hasta que termine la recarga si tarda más. La recarga se dispara al soltar después de jalar la lista unos 100 dp.

## Procesamiento e historial
`ProcesamientoRepositorio` es la única fuente de ambos:
- **Aplicar un filtro.** `POST /procesamientos` (`multipart/form-data`, partes `imagen` y `filtro`) es síncrono: responde 201 con el procesamiento en estado `lista` o un error. Cada filtro con niveles envía el parámetro de su nivel (`intensidad`, `nivel` o `direccion`) como una parte más del formulario, con el valor de la [tabla de niveles](03-componentes.md#niveles-de-los-filtros); UPS no envía ninguno. Sin nivel el servidor usa los valores por defecto. En ambos casos devuelve los aplicados en `parametros`. «Original» no es un filtro del servidor y no se envía. Cada filtro se pide sobre la foto original, no sobre el resultado de otro: el primero sube la imagen en la parte `imagen` y los siguientes envían en su lugar `originalDe`, con el id de un procesamiento ya aplicado a esa foto, para que el servidor reutilice el original sin que la imagen vuelva a viajar (contrato en [6.2.1](../../backend/api.md#621-procesar-sobre-el-original-de-otro-procesamiento)). Un procesamiento fallido se reintenta con el mismo nivel, que se reconoce por sus `parametros`. Una respuesta 200 con un procesamiento ya existente se trata igual que un 201, y un 409 `procesamiento_en_curso` se avisa sin cambiar la selección. El resultado reemplaza a la foto en Editar y Publicar recibe su dirección y el id del procesamiento.
- **Historial.** `GET /historial/fotos` por cursor, 10 fotos por página, de la que tiene el filtro más reciente a la más antigua y con filtros en cualquier estado ([Historial por foto](#historial-por-foto)). Tocar una fila abre la página de la foto con `GET /procesamientos/{id}/foto`. En el detalle, un procesamiento terminado sin `publicacionId` ofrece Publicar; con `publicacionId` ofrece Ver publicación, que abre esa publicación, y no ofrece Publicar. Al volver de Publicar el detalle vuelve a leer el procesamiento, de modo que una foto recién publicada deja de ofrecer Publicar. Una solicitud nueva, también la que falla, vuelve a pedir el historial abierto.
- **Historial por foto.** Ver [abajo](#historial-por-foto).
- **Reintentar** un procesamiento fallido baja el original (`originalUrl`, ya firmado: no lleva token) y lo envía de nuevo con el mismo filtro. Crea un procesamiento nuevo y el fallido se conserva. Sin original en el servidor, no se ofrece.
- **Guardar** baja `resultadoUrl` a un archivo temporal y lo guarda en la galería con el paquete `gal`, que pide el acceso si hace falta (en Android 11 o posterior no pide ninguno). El archivo temporal se borra siempre.
- `originalUrl` y `resultadoUrl` pueden ser nulos según el estado; la aplicación lo tolera y muestra un bloque gris.

`imagenClave` es la ruta del archivo en Supabase Storage. A diferencia de una URL firmada, la clave no cambia, por lo que se usa para guardar la imagen en caché: `ImagenApp.recurso` recibe la clave y `ImagenConClave` la usa como identidad de la imagen, de modo que una foto ya descargada se reutiliza aunque llegue con otra firma. Las métricas de GPU son privadas del propietario: solo se piden para la ficha técnica de sus propias fotos ([Historial por foto](#historial-por-foto)) y no forman parte del esquema del procesamiento.

## Historial por foto
La pestaña Historial del perfil muestra una fila por foto y la página de la foto muestra sus filtros y la ficha técnica de GPU de cada uno. El contrato está en el backend ([6.3.1 y 6.3.2](../../backend/api.md#631-get-historialfotos)).

**Fila de la lista.** El original, una flecha y los resultados superpuestos en línea recta, sin rotar y sin puntos: asoman 20 dp de cada uno y se apilan como máximo cuatro, de modo que el filtro más reciente queda a la izquierda. A la derecha van «N filtros» (todos los de la foto, en cualquier estado) y la fecha del último; la fila no muestra estado ni nombre de filtro. Un toque abre la página de la foto en su filtro más reciente.

**Página de la foto.** Abre con `GET /procesamientos/{id}/foto`, que entrega la foto con todos sus filtros y la ficha técnica de cada uno en una sola consulta. Mientras la página está abierta, el controlador guarda esa respuesta en memoria, sin bibliotecas: elegir otro filtro, deslizar entre vistas o volver a un filtro ya visto no pide nada. La respuesta se vuelve a pedir solo al volver de Publicar (para saber si la foto ya se publicó) y tras reintentar un filtro fallido. Se descarta al cerrar la página.
- **Título.** El filtro y, debajo, la variante usada (Medio, Fuerte…), que se obtiene de `parametros` con el mapa palabra a valor de los niveles. UPS y los filtros sin niveles no llevan variante.
- **Vistas.** La imagen del filtro elegido tiene vistas que se deslizan de izquierda a derecha y tienen límite: no vuelven al inicio desde la última ni a la última desde la primera. La primera es la foto; las siguientes, la ficha técnica. Unos puntos cuadrados bajo la imagen marcan la vista actual y hay uno por vista.
- **Reparto de la ficha.** Las cajas de la ficha se reparten en vistas según el alto real del área de la imagen, que depende de la pantalla y de la escala de letra. El alto de cada caja se calcula con las medidas de `AppConsola` (línea, relleno, borde y separación) y una caja nunca se parte entre dos vistas: si no cabe en la que se está llenando, pasa a la siguiente. Las cajas de GPU («n/m · GPU») y las de tiempos («n/m · TIEMPOS») van en vistas distintas; si toda la ficha cabe en una vista, es una sola y no lleva numeración. Un filtro sin cifras (que falló o sigue aplicándose) solo tiene «LA FOTO» y «PARÁMETROS». El desplazamiento vertical de una vista solo respalda a una caja más alta que la pantalla entera.
- **Filtros.** Debajo, miniaturas cuadradas: «Original» y una por cada filtro de la foto, con el nombre y, en una segunda línea más pequeña, la variante. Dos variantes del mismo filtro son dos miniaturas.
- **Acciones.** Guardar y, según `publicacionId`, Publicar o Ver publicación. Un filtro fallido ofrece Reintentar.

**Ficha técnica.** Estilo de consola, igual en los dos temas: fondo oscuro con líneas de barrido, franja amarilla con el título, cajas con borde azul y valores en la fuente monoespaciada del sistema. Las cifras salen de `metricas`:
- *Cajas de GPU:* «LA FOTO» (filtro, tamaño `ancho × alto`, píxeles, estado, los ocho primeros caracteres de `gpuSolicitudId`); «PARÁMETROS» (la palabra del nivel en amarillo y cada parámetro con el valor enviado, por ejemplo `intensidad 8,0`; «Sin parámetros» si no hay); «REPARTO» (bloque, grid y sus hilos, hilos por kernel, hilos sin píxel —los del kernel menos los píxeles— e `hilosLanzados`); «KERNELS» con orden, nombre, bloque, grid y milisegundos, y el total `msKernel`.
- *Cajas de tiempos:* «GPU» con `tiemposServicio.gpu` y sus partes (Host → Device `msCpuGpu`, kernels `msKernel`, Device → Host `msGpuCpu` y *CPU del filtro*); «SERVICIO» con decodificación, cola, GPU y codificación; «TOTAL API» con `msTotalApi`, dividido en el servicio de filtros y el resto (Storage, base y red). Cada medida lleva una barra de 24 bloques que llena la parte que ocupa del total de su caja, con al menos un bloque si hubo algún tiempo.
- *CPU del filtro* no es un campo de la API: se calcula como `tiemposServicio.gpu − msKernel − msCpuGpu − msGpuCpu`, y su barra va en gris para distinguirla de lo medido. Lo mismo ocurre con lo que queda fuera del servicio: `msTotalApi − tiemposServicio.total`.
- Los datos no disponibles se muestran como «—», sin valores inventados.

Contrato de las dos rutas:

- `GET /historial/fotos` por cursor, 10 por página: cada elemento es una foto, identificada por `originalClave`, con su `originalUrl` y todos sus procesamientos, del más nuevo al más antiguo. Las fotos van de la que tiene el procesamiento más reciente a la más antigua. Una foto no se parte entre páginas ni se repite, y los elementos repetidos se descartan por `originalClave`. No lleva métricas.
```json
{ "foto": {
  "originalClave": "", "originalUrl": "", "creado": "",
  "procesamientos": [ { "id": "", "filtro": "ups", "parametros": {}, "estado": "aplicando | lista | fallo",
    "resultadoUrl": null, "resultadoClave": null, "publicacionId": null, "creado": "" } ] } }
```
- `GET /procesamientos/{id}/foto` devuelve la misma foto con todos sus procesamientos desde el `id` de cualquiera de ellos, y añade a cada uno `metricas`, la ficha técnica de GPU, sin una consulta por filtro. Es privada del propietario y un procesamiento ajeno responde 404.
```json
{ "metricas": {
  "gpuSolicitudId": null, "ancho": 1920, "alto": 1280, "hilosLanzados": 4915200,
  "msKernel": 4.46, "msCpuGpu": 3.3, "msGpuCpu": 3.2, "msTotalServicio": 94.8, "msTotalApi": 410.2,
  "tiemposServicio": { "decodificacion": 0, "cola": 0, "gpu": 0, "codificacion": 0, "total": 0 },
  "kernels": [ { "orden": 1, "kernel": "sobel", "bloque": [16, 16], "grid": [120, 80], "hilos": 2457600, "ms": 1.1 } ] } }
```
- `msCpuGpu` es la copia de Host a Device y `msGpuCpu` la de Device a Host. Los píxeles son `ancho` por `alto`. `bloque` y `grid` tienen dos valores y `hilos` es el producto de los cuatro; `hilosLanzados` es la suma de los de todos los kernels.
- Si un procesamiento falló antes de lanzar kernels o sigue en `aplicando`, los números y `tiemposServicio` son `null` y `kernels` es una lista vacía; `gpuSolicitudId` puede venir aun así. La aplicación muestra esos datos como no disponibles, sin valores inventados, y la ficha de ese filtro queda en una sola vista.

## Caché de la edición
`EditarController` guarda en un mapa en memoria, sin bibliotecas, el procesamiento de cada variante ya aplicada a la foto que se edita, y con ello evita pedir al servidor lo que ya tiene. La clave es el filtro más el valor de su nivel (la foto es la del propio controlador): «Laplaciano · Bajo» y «Laplaciano · Fuerte» son dos entradas distintas, y cambiar de filtro o de nivel no descarta ninguna.
- **Vigencia.** Vive mientras viva el controlador: durante todo el flujo de publicación, es decir, en Editar, en Publicar y en la vuelta de Publicar a Editar para cambiar de filtro. Se descarta al publicar, al elegir otra foto (cada foto tiene su propio controlador) y al salir de Editar hacia la cámara. No se guarda en disco ni sobrevive al cierre de la aplicación.
- **Volver a una variante aplicada.** Muestra su resultado al instante y no envía ninguna solicitud, tanto al tocar de nuevo su miniatura como al volver a su filtro desde otro; abrir la fila de un filtro ya aplicado no marca ningún nivel hasta que se toca uno. Pasar por «Original» no borra nada. Solo se guardan las variantes que el servidor terminó (`lista`); una que falla no se guarda y puede reintentarse. El servidor aplica la misma regla: con el mismo original, filtro y parámetros responde 200 con el procesamiento existente en lugar de crear otra fila.
- **Origen de los filtros siguientes.** El primer filtro sube la imagen. Los siguientes envían `originalDe` con el id de un procesamiento guardado y no la imagen, de modo que todos los filtros de una foto comparten el mismo `originalClave`. Si el primero falló, no hay ninguno guardado y el siguiente vuelve a subir la imagen. Si el servidor responde 404 al origen, lo guardado se descarta y se sube la imagen una vez.
- **Publicar.** Recibe la foto con el `procesamientoId` de la variante que se ve en ese momento; con «Original» no se puede publicar.
- Las direcciones guardadas son las firmadas por el servidor, vigentes una hora; el flujo de edición dura mucho menos.

## Caché del perfil propio
`PerfilRepositorio` recuerda en memoria, sin bibliotecas, el perfil de la cuenta con sesión: nombre, descripción, avatar y contadores. Es una sola entrada, de modo que su tamaño está acotado, y no se escribe en disco.
- **Lectura.** `perfilGuardado` expone lo recordado y avisa cada vez que cambia. Al abrir Perfil, la cabecera muestra al instante lo recordado, si lo hay, y se refresca con `GET /yo` en segundo plano; si la petición falla, se conserva lo recordado. Cuando no hay nada recordado, se muestra el estado de carga habitual.
- **Actualización.** Cada respuesta de `GET /yo`, de `PATCH /yo` (editar nombre o descripción) y de `PUT /yo/avatar` (cambiar el avatar) reemplaza lo recordado. Publicar, editar o eliminar una publicación y seguir o dejar de seguir a alguien vuelven a pedir el perfil propio en segundo plano, porque sus contadores pudieron cambiar. Una respuesta solo se guarda si es de la sesión actual y más reciente que la última guardada; una respuesta tardía no pisa un dato nuevo.
- **Cierre de sesión.** Al cerrar la sesión, lo recordado se borra y una respuesta que llega después no se guarda. Otra cuenta que inicie sesión empieza sin datos de la anterior. Solo se recuerda el perfil de la cuenta con sesión: el de otras personas no.

## Caché en el teléfono
No implementado (disco): queda para más adelante, junto con la elección de bibliotecas. Las cachés en memoria están descritas [arriba](#caché-de-la-edición): la de la edición y la del [perfil propio](#caché-del-perfil-propio).

| Dato | Dónde | Vigencia |
|---|---|---|
| Sesión y token | Almacenamiento seguro ([07](07-sesion-y-token.md)) | La de Supabase |
| Imágenes ya vistas | Disco | 7 días |
| Primera página de Inicio | Disco | 5 min |
| Perfil propio | Disco (a futuro); hoy, en memoria durante la sesión | 30 min en disco |
| Primera página de publicaciones propias | Disco | 10 min |
| Historial, primera página | Disco | 2 min; nunca si hay algo en "aplicando" |
| Páginas siguientes y otros perfiles | Memoria | Mientras viva la pantalla |
| Comentarios | Memoria | No se guardan en disco porque se actualizan en tiempo real |

Un dato vencido no se borra: se muestra y se actualiza. Las vigencias están pendientes de definición.

**Bibliotecas**
| Para | Usar | Por qué |
|---|---|---|
| Imágenes | `cached_network_image` | Disco y memoria; `cacheKey` para usar la clave y `memCacheWidth` para no decodificar de más ([API](https://pub.dev/documentation/cached_network_image/latest/cached_network_image/CachedNetworkImage-class.html)) |
| Datos en JSON | `hive_ce` | Clave y valor, ligera ([pub.dev](https://pub.dev/documentation/hive_ce/2.23.3/)) |
| Preferencias sueltas | `shared_preferences` | Solo ajustes simples, nunca tokens |
| Relaciones o consultas | No se requiere | Si el proyecto crece, `drift` o `sqflite` |

Todo el acceso al caché pasa por `servicios/cache/`. Cada entrada guarda su fecha y la versión del esquema; si la versión cambia, la entrada se descarta. Las claves incluyen el id del usuario y al cerrar sesión se borra todo el caché.

