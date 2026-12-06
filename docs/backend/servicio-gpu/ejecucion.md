# Ejecución en GPU

Parte de la documentación del [servicio de filtros en GPU](../servicio-gpu.md).

## 1. Kernels

| Kernel | Entrada | Salida | Uso |
|---|---|---|---|
| `convolucion_rgb` | 3 canales | 3 canales | Media, Nitidez, Relieve |
| `convolucion_gris` | 1 canal | 1 canal | Gaussiano y Laplaciano |
| `sobel` | 1 canal | 1 canal | UPS (ya no se ofrece como filtro propio) |
| `colorear_ups` | gris y bordes | 3 canales | UPS |
| `cromatica` | 3 canales | 3 canales | Aberración cromática |

Se prefiere un kernel por tarea frente a un kernel genérico con ramas condicionales.

## 2. Configuración de lanzamiento

- Bloques bidimensionales de 16×16 hilos (`BLOQUE`), con un hilo por píxel.
- La malla se redondea hacia arriba para cubrir la imagen completa; los hilos que quedan fuera
  de ella terminan sin escribir.
- Las imágenes se procesan en `float32` con valores de 0 a 255. Las imágenes en color se
  almacenan con los canales intercalados (R, G, B por píxel).

## 3. Tratamiento de bordes

Cuando la máscara excede los límites de la imagen, se toma el valor del píxel más cercano
dentro de ella (replicación de borde). La práctica 03 asignaba 0 a esos vecinos, lo que
oscurece la orilla y produce un marco negro de 10 píxeles con la máscara de 21×21.

## 4. Memoria

- La máscara se guarda en memoria constante (hasta 21×21 coeficientes) y se copia antes de
  cada lanzamiento. `sobel`, `colorear_ups` y `cromatica` no la usan: sus pocos coeficientes
  van como argumentos del kernel (dirección, fuerza o variante), no como una máscara entera.
- Cuando un filtro encadena varios kernels (gaussiano y Laplaciano, o Sobel y colores), los
  datos intermedios permanecen en la GPU.
- Los búferes de salida se inicializan con NaN, de modo que un píxel no calculado se detecta
  durante la validación.
- La memoria reservada se libera al terminar cada solicitud, también cuando ocurre un error.

## 5. Concurrencia

Un único hilo es propietario del contexto CUDA y ejecuta todas las solicitudes. Las
solicitudes pendientes esperan en una cola de tamaño limitado.

## 6. Métricas por solicitud

Conforme a la rúbrica, cada solicitud registra: filtro, ancho, alto, dimensiones de bloque y
de malla, total de hilos lanzados, tiempo de kernel (la suma, si se ejecutan varios), tiempo
de copia CPU→GPU y GPU→CPU, y estado. Los tiempos se miden con eventos CUDA.
