# Filtros del servicio de GPU

Parte de la documentación del [servicio de filtros en GPU](../servicio-gpu.md). Las máscaras y
los parámetros están definidos en `src/filtros.py`.

## 1. Resumen

Todos los filtros reciben una foto RGB de 8 bits. Media, Nitidez, Relieve, UPS y Cromática
devuelven color; Laplaciano devuelve escala de grises.

| Filtro | Pasos | Parámetro | Valores | Por defecto |
|---|---|---|---|---|
| Media | Convolución RGB con máscara de promedio k×k | `nivel` | bajo (k=3), medio (k=9), fuerte (k=21) | medio |
| Nitidez | Convolución RGB con máscara de nitidez mezclada | `intensidad` | 0 a 2 | 1 |
| Laplaciano | Gris, suavizado gaussiano 5×5 y Laplaciano, valor absoluto | `intensidad` | 3 a 10 | 6 |
| Relieve | Convolución RGB con máscara de relieve mezclada | `intensidad` | 0 a 2 | 1 |
| UPS | Gris, Sobel y colores UPS | Ninguno | | |
| Cromática | Desplazamiento de rojo y azul | `variante` | horizontal, vertical, extremo | horizontal |

Todos los filtros terminan con el paso a 8 bits (redondeo y recorte entre 0 y 255).

Sobel ya no se ofrece como filtro propio. Su función y su kernel se mantienen porque el filtro
UPS los usa; `/api/filtros` no lo lista.

## 2. Dónde actúa cada parámetro

| Parámetro | Momento | Dónde | Qué cambia |
|---|---|---|---|
| `nivel` (Media) | Antes de la convolución | CPU, `mascara_media` | Tamaño k de la máscara |
| `intensidad` (Nitidez, Relieve) | Antes de la convolución | CPU, `mezclar` | Coeficientes de la máscara |
| `intensidad` (Laplaciano) | Antes de la convolución | CPU, `laplaciano` | Coeficientes del Laplaciano |
| Fuerza de bordes de UPS (fija en 0,4) | Dentro del kernel | GPU, `colorear_ups` | Peso del color de borde |
| `variante` (Cromática) | Dentro del kernel | GPU, `cromatica` | Eje y distancia del desplazamiento |

Los parámetros de Media, Nitidez, Relieve y Laplaciano cambian la máscara antes de la
convolución, que siempre corre en la GPU. Construir una máscara en CPU cuesta, como mucho, 441
operaciones, sin importar el tamaño de la imagen.

## 3. Descripción de cada filtro

**Media.** Cada píxel se reemplaza por el promedio de su vecindario de k×k. Un k mayor da un
desenfoque más fuerte, pero cada hilo hace k² multiplicaciones, así que el tiempo de kernel crece
con k².

**Nitidez.** Resta a cada píxel una parte de sus vecinos, lo que acentúa los contornos. La máscara
usada es `identidad + intensidad · (nitidez − identidad)`. Con intensidad 0 la foto no cambia; con
valores mayores que 1 el efecto se exagera. La máscara suma 1 para cualquier intensidad, así que
las zonas uniformes conservan su color.

**Laplaciano.** Marca los cambios bruscos de brillo. Antes se aplica un suavizado gaussiano 5×5
(coeficientes binomiales 1-4-6-4-1, normalizados entre 256), para que el ruido del sensor y los
artefactos de compresión JPEG no se vean como bordes. La intensidad multiplica los coeficientes del
Laplaciano. Luego la CPU toma el valor absoluto y pasa a 8 bits. Por eso la salida es gris.

**Relieve.** Usa una máscara que suma 1 y cuyo resultado es `identidad + intensidad · (relieve −
identidad)`. Un píxel con vecinos más claros abajo a la derecha se aclara, y uno con vecinos más
claros arriba a la izquierda se oscurece: el efecto parece un grabado.

**UPS.** Convierte la foto a gris y usa el brillo de cada píxel para elegir un color de fondo dentro
de un degradado del azul `#013871` (zonas oscuras) al amarillo `#FFC72C` (zonas claras). Encima
dibuja los bordes de Sobel con el color contrario al fondo, con una fuerza de 0,4. Los bordes se
calculan en la GPU y no salen de ella antes del color final.

**Cromática.** Desplaza el canal rojo y el canal azul en sentidos opuestos, y deja el verde en su
sitio. Por eso en los bordes aparecen franjas de color que no estaban en la foto original. Las
variantes son:

| `variante` | Rojo | Verde | Azul |
|---|---|---|---|
| horizontal | 6 px a la derecha | sin mover | 6 px a la izquierda |
| vertical | 6 px hacia abajo | sin mover | 6 px hacia arriba |
| extremo | 14 px a la derecha | sin mover | 14 px a la izquierda |

Los desplazamientos se recortan en el borde de la imagen: un píxel que pide un vecino fuera de la
foto toma el del borde más cercano.

## 4. Ejemplos de cálculo

Los ejemplos usan un solo canal y el mismo vecindario de 3×3, con el píxel central en 130:

```
100 100 100
100 130 140
100 140 160
```

**Media con `nivel = bajo` (k = 3).** Cada coeficiente vale 1/9. La suma de los nueve valores es
1070:

(100·5 + 130 + 140 + 140 + 160) / 9 = 1070 / 9 = 118,9 → **119**

**Nitidez.** Los cuatro vecinos en cruz suman 480 (100 + 100 + 140 + 140). La máscara aplicada
pondera el centro con `1 + 4·i` y cada vecino en cruz con `−i`:

| Intensidad | Cálculo | Resultado |
|---|---|---|
| 0 | 1·130 | 130 |
| 0,5 | 3·130 − 0,5·480 | 150 |
| 1 | 5·130 − 1·480 | 170 |
| 2 | 9·130 − 2·480 | 210 |

**Relieve.** Con la misma idea, `relieve − identidad` aplicado al vecindario da
−2·100 − 1·100 − 1·100 + 1·140 + 1·140 + 2·160 = 200. El resultado es `130 + intensidad · 200`:

| Intensidad | Resultado |
|---|---|
| 0 | 130 |
| 0,5 | 230 |
| 1 | 330, recortado a 255 |
| 2 | 530, recortado a 255 |

**Laplaciano.** Con intensidad 6, sin el gaussiano previo para simplificar, los coeficientes son
`0 6 0 / 6 −24 6 / 0 6 0`. El resultado de la GPU es 6·480 − 24·130 = −240, y la CPU toma el valor
absoluto: **240**. Multiplicar los coeficientes por la intensidad da el mismo resultado que
multiplicar después la respuesta por la intensidad, porque el valor absoluto de `c · x` es
`c · |x|` cuando c es positivo.

**Cromática.** Cada píxel de salida toma su rojo del píxel desplazado 6 posiciones a la derecha
(variante horizontal) y su azul del desplazado 6 posiciones a la izquierda. Para ver el mecanismo
con el vecindario anterior, supóngase un desplazamiento de 1 px (no es el valor del filtro): el
rojo del píxel central (130) pasa a ser el del vecino de la derecha (140), y el verde no cambia.
No hay sumas ni multiplicaciones: el kernel solo copia un valor de otra posición.

## 5. Cómo se implementan

Cada paso de un filtro se asigna en la clase `Pasos` de `filtros.py`. Ahí se elige si el paso
corre en CPU (Pillow y NumPy, en `utils/imagen.py`) o en GPU (los kernels de `gpu/kernels.py`).
Cambiar esa asignación no toca los filtros ni la API. Los pasos que hoy corren en CPU son la
conversión a gris, el valor absoluto, el paso a 8 bits y la construcción de las máscaras.
