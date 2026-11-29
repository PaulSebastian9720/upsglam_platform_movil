# Imágenes y zoom

## Marcos fijos
Todas las fotos se muestran con `ImagenApp`. El espacio de la imagen se reserva antes de cargarla, para que el contenido no cambie de posición. Una foto se ve siempre completa dentro de su marco, sin deformarla ni recortarla. Si su proporción no coincide con la del marco, quedan bandas del color de superficie del tema (oscuro o claro), distinto del fondo de la página, de modo que el marco se lee como un cuadro fijo: una foto 16:9 queda centrada dentro de su cuadro y no parece una tira suelta. Las bandas no tienen bordes ni esquinas redondas. En las cuadrículas, una separación fina de 2 entre celdas completa la lectura de cada cuadro. El avatar, que es circular, sí llena su marco y se recorta al centro.

| Marco | Proporción o tamaño | Esquinas |
|---|---|---|
| Publicación | Todo el ancho, 5:6 (390 × 468) | Rectas |
| Cuadrícula de perfil | 3 columnas, 129 × 150, separación 2 | Rectas |
| Portada de login | Todo el ancho, 390 × 192 | Rectas |
| Cámara | Todo el ancho, 3:4, entre la barra de arriba y la de abajo; sin recorte | Rectas |
| Edición | Todo el ancho, hasta el panel | Rectas |
| Historial | 64 × 64 | Rectas |
| Publicar, miniatura | 124 × 190 | Rectas |
| Nivel de Media | 106 × 72 | 10 |
| Rueda de filtro | 64 | Círculo |
| Avatar | 36 feed, 38 comentarios, 54 listas, 88 perfil, 132 editar | Círculo |

En Editar, la foto empieza debajo de la barra de estado del teléfono, de modo que detrás de esta siempre queda el fondo de la página y sus iconos son claros en el tema oscuro y oscuros en el claro, con cualquier foto.

Ningún marco modifica el archivo: el enviado y el resultado conservan su tamaño y su proporción, sea una foto de la cámara (3:4) o una panorámica o vertical de la galería. La foto que se envía sale optimizada desde la cámara o la galería (WEBP, lado mayor de 2560 px), según [11-camara](11-camara.md#optimización).

## Zoom
**Sobre la misma foto** (publicaciones en Inicio y Ver publicación, Editar e Historial): `ZoomEnSitio`.
- Al pellizcar con dos dedos, la foto se amplía en su lugar, por encima del resto y con el fondo oscurecido. La escala va de 1 a 4.
- Al soltar, la foto vuelve a su posición. Con un dedo la lista se desplaza con normalidad; mientras la foto está ampliada, la lista no se mueve.

**En una pantalla nueva** (la foto de perfil y la foto de Nueva publicación y de Editar publicación): `VisorImagen`.
- Se abre al tocar la foto de perfil, o la foto de Nueva publicación o de Editar publicación, y la muestra completa, sin recorte, sobre fondo negro con `InteractiveViewer`.
- La escala va de 1 a 4. El doble toque alterna entre 1 y 2. Deslizar hacia abajo cierra el visor, solo en escala 1.

No hay zoom en cuadrículas, ruedas ni avatares de listas.

## Rendimiento
- Las imágenes se decodifican al tamaño del marco, no al del archivo.
- Las cuadrículas y el historial usan miniaturas; la imagen grande se carga solo al abrirla.
- Mientras carga, el marco se muestra como un bloque de color `campo`; cuando llega la foto, las bandas pasan al color de superficie del tema. Si falla, se muestra el icono `alerta` y un toque la vuelve a pedir: `ImagenApp` la saca del caché y repite la carga, también si el reintento falla. Se anuncia como un botón «Reintentar cargar la foto».
- El estado de un controlador guarda solo la referencia de una imagen, nunca la imagen.
- Al pellizcar en el visor, el contenido de fondo no se mueve.

