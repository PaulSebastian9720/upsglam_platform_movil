# Componentes

Un elemento se convierte en componente cuando se usa en dos o más páginas. Si lo usa una sola página, se ubica en la carpeta de esa página.

| Componente | Para qué | Recibe |
|---|---|---|
| BarraPrincipal | Menú inferior | pestaña activa |
| AppAlerta | Todas las alertas y confirmaciones | tipo de alerta, vista previa opcional que sustituye al icono |
| BotonPrincipal | Acción amarilla | texto, acción, cargando |
| BotonSecundario | Acción con borde | texto, icono, acción, cargando |
| CampoTexto | Todos los campos, con etiqueta flotante: aparece dentro del campo y sube al borde al enfocarlo. Con un error visible se revalida con cada cambio ([06](06-formularios.md#cuándo-se-valida)) | etiqueta, validador, tipo, líneas, dato del que depende |
| AppIcono | Todos los iconos | nombre, tamaño, color, descripción |
| ImagenApp | Todas las fotos. Las del servidor llevan la ruta estable del archivo como clave de caché, porque su dirección firmada cambia en cada consulta | origen, clave de caché, marco |
| VisorImagen | Zoom en ventana nueva: solo la foto de perfil | imagen |
| ZoomEnSitio | Zoom con dos dedos sobre la misma foto de una publicación | foto |
| AvatarUsuario | Foto de perfil | imagen, tamaño |
| TarjetaPublicacion | Publicación en Inicio y Ver publicación | publicación, acciones |
| RuedaFiltro | Filtros en Editar | filtro, seleccionada, cargando, bloqueada, falló |
| ListaPaginada | Toda lista con páginas por cursor ([08](08-datos-y-cache.md#paginación)); también como sliver dentro de un `CustomScrollView` y con un control para volver a pedirla desde el principio | función que pide una página, id del elemento, widgets de fila, de carga, de lista vacía y de fallo |
| HojaApp (no implementado) | Hojas inferiores; por ahora los comentarios usan una hoja propia | título, contenido |
| EncabezadoPagina | Flecha y título | título, acción |
| BotonRedondo | Icono sobre una foto | icono, descripción, acción |
| SelectorFiltro | Fila de ruedas, en editar | filtro elegido, filtro que se está aplicando, acción |
| FilaNiveles | Fila de miniaturas de los niveles de un filtro, en editar (vive en la carpeta de la página) | niveles, nivel marcado, nivel que se aplica, acción |
| EstadoVacio | Sin datos o error con reintento | mensaje, acción |
| AvisoPublicacionesNuevas | Pastilla flotante de Inicio con las publicaciones nuevas de otras personas; vive en la carpeta de la página ([08](08-datos-y-cache.md#publicaciones-nuevas-en-inicio)) | cantidad, acción |
| IndicadorRecarga | Círculo con arco giratorio que muestra Inicio mientras se desliza hacia abajo y se recarga; vive en la carpeta de la página | modo del control de recarga, distancia jalada |

## Botones
- Alto 46, radio 10 y margen interno 16. Ocupan todo el ancho o la mitad, con separación de 12.
- El botón amarillo se usa para una sola acción por pantalla; el resto lleva borde.
- Las acciones destructivas usan botón rojo y siempre piden confirmación.
- Al pulsarlo, el botón se deshabilita y muestra un indicador de carga hasta terminar, sin cambiar de tamaño.
- El texto es un verbo seguido del objeto cuando hace falta: "Guardar cambios", no "Aceptar".

## RuedaFiltro
Círculo de 64 dp. La rueda seleccionada lleva un borde amarillo de 3. Mientras se aplica un filtro, solo esa rueda muestra la imagen oscurecida y un indicador circular; las demás quedan bloqueadas: se atenúan (opacidad 0,4) y no responden al toque. Si el filtro falla, muestra un icono de alerta en rojo. "Original" es siempre la primera. En Editar, un toque en la rueda con una solicitud en curso, sea la misma u otra, no envía nada.

## Niveles de los filtros
La persona elige la variante de un filtro por una palabra; el valor numérico o de opción solo viaja al servidor. Cada filtro tiene un único mapa de palabra a valor (`NivelFiltro`), que comparten Editar y cualquier pantalla que muestre la variante usada.

| Filtro | Parámetro | Niveles y valor enviado |
|---|---|---|
| Nitidez | `intensidad` (de 0 a 2) | Mínimo `0.25` · Bajo `0.5` · Medio `1` · Fuerte `1.5` · Máximo `2` |
| Relieve | `intensidad` (de 0 a 2) | Mínimo `0.25` · Bajo `0.5` · Medio `1` · Fuerte `1.5` · Máximo `2` |
| Laplaciano | `intensidad` (de 3 a 10) | Mínimo `3` · Bajo `4` · Medio `6` · Fuerte `8` · Máximo `10` |
| Media | `nivel` | Bajo `bajo` (3×3) · Medio `medio` (9×9) · Fuerte `fuerte` (21×21) |
| Cromática | `variante` | Vertical `vertical` · Horizontal `horizontal` · Extremo `extremo` |
| UPS | — | Sin niveles |

El nivel central de cada fila (Medio; Horizontal en Cromática) coincide con el valor por defecto del servidor.

**Sobel, retirado.** Ya no es un filtro del servidor (lo reemplazó Cromática) y no aparece en la rueda de Editar (`Filtro.sobel.seleccionable` es falso), pero el modelo lo sigue reconociendo con su nombre, sus niveles (`direccion`: Horizontal, Vertical, Ambas) y su miniatura, para que una foto o una publicación de antes de que se retirara se siga mostrando bien.

**Comportamiento en Editar.**
- Tocar la rueda de un filtro con niveles abre su fila de miniaturas de ejemplo. Ningún nivel viene marcado, la foto no cambia y no se llama al servidor.
- Tocar una miniatura aplica ese nivel con una sola solicitud a `POST /procesamientos`; no hay botón Aplicar. Mientras se aplica, la rueda del filtro gira, la miniatura tocada lleva el borde amarillo, el resto de las ruedas y de las miniaturas se atenúa (opacidad 0,4) y no responde, y Publicar queda inactivo. Al terminar, la miniatura queda marcada y Publicar se activa.
- Volver a tocar un nivel que ya se aplicó muestra su resultado guardado sin llamar al servidor ([caché de la edición](08-datos-y-cache.md#caché-de-la-edición)).
- UPS no tiene niveles: tocar su rueda aplica el filtro directamente, igual que «Original» vuelve a la foto sin procesar. Ninguno de los dos muestra la fila.
- Si el servidor rechaza el intento, la fila sigue abierta sin ningún nivel marcado y la foto es la anterior; Reintentar repite el mismo nivel.

**Fila de miniaturas (`FilaNiveles`).**
- Las miniaturas son fotos de ejemplo fijas, no se generan por cada foto, y tienen las esquinas rectas. Debajo de cada una va el nombre del nivel; la marcada lleva borde amarillo de 3 y su nombre en amarillo.
- Con tres niveles (Media y Cromática) las miniaturas miden 106 × 72 y ocupan la fila completa. Con cinco miden 100 × 68 y la fila se desliza en horizontal con ajuste a cada miniatura: se ven tres y asoma la cuarta.
- Cada miniatura lleva una descripción para lectores de pantalla con el filtro y el nivel («Laplaciano, nivel Fuerte»).

## AvisoPublicacionesNuevas
Pastilla de 44 de alto y radio 22, sin icono, con el texto «1 publicación nueva» o «N publicaciones nuevas» y 20 de relleno a cada lado. Fondo y borde de 1 como los campos, texto en Figtree 600 de 15 y un anillo de 4 con el color del fondo de la pantalla. Se coloca centrada, a 128 de la parte inferior, de modo que quede sobre el menú. Se anuncia a los lectores de pantalla como un botón con la descripción «Ver N publicaciones nuevas». Los colores y las medidas salen del tema.

## IndicadorRecarga
Círculo de 44 con el color de los campos; dentro, un aro del color del borde y un arco amarillo de un cuarto de vuelta, con extremos redondos, de 26 de lado y 3 de grosor. Al jalar crece hasta su tamaño sin girar; al soltar gira una vuelta cada 0,9 s. Se anuncia como «Recargando Inicio». El gesto de deslizar hacia abajo para recargar es exclusivo de Inicio ([08](08-datos-y-cache.md#publicaciones-nuevas-en-inicio)).

## Estados
- **Carga:** bloques grises con la forma final del contenido, para que nada cambie de posición. No se muestra una pantalla en blanco.
- **Vacío y error:** `EstadoVacio`, con una acción.
- **Recarga:** el contenido anterior se mantiene mientras llega el nuevo. En Inicio, la recarga por deslizamiento muestra además `IndicadorRecarga`.

## Restricciones
- No se copia un componente para cambiar un detalle; en su lugar se le agrega un parámetro.
- Los componentes no contienen textos ni datos fijos.
