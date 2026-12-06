# Filtros del servicio de GPU

Parte de la documentación del [servicio de filtros en GPU](../servicio-gpu.md).

## 1. Filtros

Todos los filtros reciben una imagen RGB de 8 bits. Media, Nitidez, Relieve, UPS y
Cromática devuelven una imagen en color; Laplaciano la devuelve en escala de grises.

Sobel ya no se ofrece como filtro propio: queda retirado de `PARAMETROS` y de `FILTROS` en
`filtros.py`, así que `/api/filtros` no lo anuncia y `/api/procesar` responde 422 si se
pide. Su kernel, su función `sobel` y el método `MotorGpu.sobel` siguen en el código sin
cambios porque UPS los usa internamente.

| Filtro | Secuencia de pasos | Parámetro | Valores | Por defecto |
|---|---|---|---|---|
| Media | `convolucion_rgb` con máscara de promedio k×k | `nivel` | bajo (3), medio (9), fuerte (21) | medio |
| Nitidez | `convolucion_rgb` con máscara de nitidez | `intensidad` | 0 a 2 | 1 |
| Laplaciano | gris, `convolucion_gris` (gaussiano 5×5 y Laplaciano × intensidad), valor absoluto | `intensidad` | 3 a 10 | 6 |
| Relieve | `convolucion_rgb` con máscara de relieve | `intensidad` | 0 a 2 | 1 |
| UPS | gris, `sobel` y `colorear_ups` | — | — | — |
| Cromática | `cromatica` | `variante` | horizontal, vertical, extremo | horizontal |

Todos los filtros terminan con la conversión a 8 bits.

Detalles de diseño:

- **Intensidad en Nitidez y Relieve.** La máscara aplicada es
  `(1 − i)·identidad + i·máscara`. Por la linealidad de la convolución, el resultado equivale a
  mezclar la imagen original con la filtrada, pero se obtiene en una sola pasada. Con `i = 0`
  la imagen no cambia y con `i > 1` el efecto se acentúa.
- **Laplaciano del gaussiano.** Antes del Laplaciano se aplica un suavizado gaussiano de 5×5
  (coeficientes binomiales 1-4-6-4-1, normalizados entre 256). Sin este paso, el ruido del
  sensor y los artefactos de compresión JPEG aparecen como bordes. Sobel no lo requiere,
  porque su máscara ya incluye un suavizado 1-2-1.
- **Sobel (retirado como filtro propio).** `horizontal` resalta los bordes horizontales
  (|gy|), `vertical` los verticales (|gx|) y `ambas` calcula la magnitud √(gx² + gy²). Sigue
  en el código, sin un endpoint propio, porque UPS lo necesita.
- **Relieve.** La máscara suma 1, de modo que las zonas uniformes conservan su color.
- **UPS.** El nivel de gris determina el color de fondo dentro de un degradado del azul
  #013871 (zonas oscuras) al amarillo #FFC72C (zonas claras). Sobre ese fondo se trazan los
  bordes de Sobel con el color opuesto al del fondo, con una fuerza de 0,4.
- **Cromática.** Desplaza el canal rojo y el azul en sentidos opuestos; el verde no se
  mueve. No usa `convolucion_rgb` porque esa convolución aplica la misma máscara a los tres
  canales, y aquí cada canal necesita una máscara distinta (ver el ejemplo en la
  sección 1.3).

### 1.1 Dónde actúa cada parámetro

| Parámetro | Momento | Dónde | Qué modifica |
|---|---|---|---|
| `nivel` (Media) | Antes de la convolución | CPU, `mascara_media` | Tamaño k de la máscara |
| `intensidad` (Nitidez, Relieve) | Antes de la convolución | CPU, `mezclar` | Coeficientes de la máscara |
| `intensidad` (Laplaciano) | Antes de la convolución | CPU, `laplaciano` | Multiplica los coeficientes de la máscara |
| Fuerza de bordes (UPS, fija en 0,4) | Durante el kernel | GPU, `colorear_ups` | Peso del color de borde |
| `variante` (Cromática) | Durante el kernel | GPU, `cromatica` | Cuánto y en qué eje se desplazan rojo y azul |

Construir o mezclar una máscara en CPU cuesta a lo sumo 441 operaciones, sin importar el
tamaño de la imagen; la convolución, que recorre todos los píxeles, se ejecuta siempre en GPU.
Todo parámetro actúa sobre la máscara o dentro del kernel; ninguno se aplica sobre la imagen
resultante. Después de la GPU solo quedan el valor absoluto (Laplaciano) y el paso a 8 bits.

### 1.2 Ejemplo de cálculo

Los ejemplos siguientes usan un solo canal y el mismo vecindario de 3×3, con el píxel central
en 130:

```
100 100 100
100 130 140
100 140 160
```

La convolución multiplica cada vecino por el coeficiente de la máscara que le corresponde y
suma los productos.

**Media.** Con `nivel = bajo` (k = 3) cada coeficiente vale 1/9:

(100·5 + 130 + 140 + 140 + 160) / 9 = 1070 / 9 = 118,9 → **119**

`medio` y `fuerte` promedian 81 y 441 vecinos (máscaras de 9×9 y 21×21). El desenfoque
aumenta y también el costo: cada hilo realiza k² multiplicaciones, por lo que el tiempo de
kernel crece aproximadamente con k² (en la MX230, 6 ms, 51 ms y 250 ms para una imagen de
1920×1280).

**Nitidez.** La máscara aplicada es `identidad + i·(nitidez − identidad)`:

```
identidad          nitidez            nitidez − identidad
0  0  0            0 -1  0            0 -1  0
0  1  0           -1  5 -1           -1  4 -1
0  0  0            0 -1  0            0 -1  0
```

| i | Máscara aplicada | Cálculo | Resultado |
|---|---|---|---|
| 0 | `0 0 0 / 0 1 0 / 0 0 0` | 1·130 | 130 |
| 0,5 | `0 -0.5 0 / -0.5 3 -0.5 / 0 -0.5 0` | 3·130 − 0,5·480 | 150 |
| 1 | `0 -1 0 / -1 5 -1 / 0 -1 0` | 5·130 − 480 | 170 |
| 2 | `0 -2 0 / -2 9 -2 / 0 -2 0` | 9·130 − 2·480 | 210 |

480 es la suma de los cuatro vecinos en cruz (100 + 100 + 140 + 140). La máscara suma 1 con
cualquier `i`, de modo que una zona uniforme no cambia; solo se amplifica la diferencia entre
el píxel y sus vecinos.

**Relieve.** Misma fórmula con la máscara de relieve:

```
relieve            relieve − identidad
-2 -1  0           -2 -1  0
-1  1  1           -1  0  1
 0  1  2            0  1  2
```

Aplicada al vecindario, `relieve − identidad` da
−2·100 − 1·100 − 1·100 + 1·140 + 1·140 + 2·160 = 200, y el resultado es `130 + i·200`:

| i | Máscara aplicada | Resultado |
|---|---|---|
| 0 | identidad | 130 |
| 0,5 | `-1 -0.5 0 / -0.5 1 0.5 / 0 0.5 1` | 230 |
| 1 | `-2 -1 0 / -1 1 1 / 0 1 2` | 330 → 255 tras el recorte |
| 2 | `-4 -2 0 / -2 1 2 / 0 2 4` | 530 → 255 tras el recorte |

El coeficiente central vale 1 para cualquier `i`, por eso se conserva el color de las zonas
uniformes. Un píxel con vecinos más claros abajo a la derecha se aclara y uno con vecinos más
claros arriba a la izquierda se oscurece, lo que produce el efecto de grabado.

**Laplaciano.** La intensidad multiplica los coeficientes. Con `intensidad = 6` (y sin el
gaussiano previo, para simplificar):

```
laplaciano         × 6
0  1  0            0   6   0
1 -4  1            6 -24   6
0  1  0            0   6   0
```

La GPU obtiene 6·480 − 24·130 = −240 y la CPU solo calcula el valor absoluto: **240**. Como
|c·L| = c·|L| para c > 0, el resultado es el mismo que multiplicar |−40| por 6 después de la
convolución, pero el factor se aplica en la GPU. El mínimo del rango es 3 porque con valores
menores los bordes salen casi negros.

### 1.3 Cromática: máscara de desplazamiento

Cromática no promedia ni resta vecinos: cada canal usa una máscara con un solo coeficiente
en 1 y el resto en 0 (una máscara de desplazamiento, o delta desplazada), que simplemente
copia el valor de un vecino descentrado. Con este vecindario de un solo canal:

```
10 20 30
40 50 60
70 80 90
```

la máscara "copiar el vecino de la derecha" da 50·0 + 60·1 + (el resto)·0 = **60**: el
píxel central toma el valor que tenía su vecino, como si la imagen se hubiera corrido un
paso hacia la izquierda.

```
máscara "copiar el vecino de la derecha" (desplazar 1 px)
0 0 0
0 0 1
0 0 0
```

El filtro aplica una máscara así, con el 1 en una posición distinta, a cada canal:

| `variante` | Rojo | Verde | Azul |
|---|---|---|---|
| horizontal | +6 px en X | sin desplazar (máscara identidad) | −6 px en X |
| vertical | +6 px en Y | sin desplazar | −6 px en Y |
| extremo | +14 px en X | sin desplazar | −14 px en X |

Como el rojo se lee de un lado y el azul del otro, en los bordes de la imagen quedan franjas
de color que no estaban en la foto original: el efecto de aberración cromática o "glitch".
El verde queda fijo para servir de referencia de dónde estaba cada borde. Fuera de ese
desplazamiento no hay multiplicaciones que acumular, así que no hace falta la memoria
constante `mascara` de las demás convoluciones (sección 4 de
[ejecucion.md](ejecucion.md#4-memoria)): el kernel `cromatica` recibe `variante` como un
entero y decide el desplazamiento con un `if`, igual que `sobel` decide su dirección.
