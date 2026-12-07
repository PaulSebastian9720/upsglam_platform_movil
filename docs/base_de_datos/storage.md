# Storage

Storage guarda los archivos de imagen en tres buckets. La base de datos guarda solo la ruta
de cada archivo; nunca la URL, porque las URL firmadas caducan.

Los buckets y sus políticas se crean con la
[migración de Storage](../../infra/supabase/migrations/20261126120300_storage.sql).

## Buckets

| Bucket | Acceso | Tamaño máximo | Formatos | Contenido |
|---|---|---|---|---|
| `originales` | Privado | 25 MB | JPEG, PNG, WEBP | Foto tal como la envió el usuario |
| `resultados` | Privado | 50 MB | JPEG | Foto con el filtro aplicado; es también la imagen de la publicación |
| `avatares` | Público | 2 MB | JPEG, PNG, WEBP | Foto de perfil |

El límite de 25 MB de `originales` coincide con el del servicio de GPU. El de `resultados` es
el máximo por archivo del plan gratuito, y el servicio siempre entrega JPEG. Storage aplica
estos límites a cualquier subida, aunque la haga el backend.

## Rutas

```
originales/{usuario_id}/{procesamiento_id}.jpg|png|webp
resultados/{usuario_id}/{procesamiento_id}.jpg
avatares/{usuario_id}/{id_nuevo}.jpg|png|webp
```

- La primera carpeta es siempre el id del dueño. Las políticas de lectura se basan en ella.
- `procesamiento_id` une los tres elementos de una misma solicitud: el original, el resultado
  y la fila de `procesamientos`. La imagen de una publicación es el mismo resultado; no se
  copia.
- Cada avatar nuevo tiene un nombre nuevo (`id_nuevo`). Así cambia también su URL pública y
  los navegadores no muestran la foto antigua desde caché.

### Varios procesamientos de una misma foto

Si el usuario aplica varios filtros a la misma foto, el original se sube una sola vez, con el
`procesamiento_id` del primer procesamiento. Los demás procesamientos guardan la misma ruta en
`procesamientos.original_clave`. No hay tablas adicionales para esta relación: la clave
agrupa las filas de una misma foto. El original se borra cuando se elimina el último
procesamiento que lo referencia.

## Quién escribe y quién lee

**Escritura.** Solo el backend sube y borra archivos, con la clave secreta. Las subidas no
sobrescriben: el backend envía `x-upsert: false`, así que una ruta ya existente se rechaza.
No hay políticas de `INSERT`, `UPDATE` ni `DELETE` para la clave pública, de modo que ningún
usuario puede reemplazar ni borrar imágenes, propias o ajenas.

**Lectura.**

| Bucket | Cómo se lee |
|---|---|
| `originales`, `resultados` | URL firmada generada por el backend en cada consulta, con vigencia de 3600 segundos (una hora). Además, la política permite a cada usuario leer directamente los archivos de su propia carpeta |
| `avatares` | URL pública sin firma, guardada en `perfiles.avatar_url`. Como el bucket es público, la URL funciona sin sesión, pero nadie puede listar sus archivos |

## Ciclo de vida de una imagen

1. El backend recibe la foto en memoria, sin escribirla en disco. Crea el procesamiento en
   estado `aplicando` y sube el original.
2. Envía la foto al servicio de GPU. El servicio guarda el resultado durante `TTL_MIN`
   (10 minutos) para que el backend lo descargue.
3. Si el procesamiento termina bien, el backend sube el resultado a `resultados`, guarda las
   métricas y los kernels, y pasa el estado a `lista`.
4. Si falla, pasa el estado a `fallo` con el código del servicio. El original se conserva para
   que el historial muestre la imagen afectada. No hay resultado ni métricas.
5. Borrado: al cambiar de avatar se borra el anterior. Al borrar un procesamiento o una cuenta,
   el backend borra sus archivos, porque borrar una fila no elimina archivos en Storage.

El estado de cada procesamiento se describe en [modelo.md](modelo.md#estados-de-un-procesamiento).

## Formato de la foto que envía la app

La aplicación móvil convierte la foto antes de enviarla: WEBP, calidad 85 y lado mayor de
2560 píxeles como máximo. Con esas medidas, cada procesamiento ocupa unos 2 MB. El servidor
también acepta JPEG y PNG dentro de los límites del bucket.

## Límites del plan gratuito

| Límite | Valor | ¿Se recupera al borrar archivos? |
|---|---|---|
| Tamaño por archivo | 50 MB | No aplica |
| Espacio total | 1 GB | Sí |
| Transferencia | 5 GB al mes | No; se restablece cada mes |

Estos valores son los del plan gratuito de Supabase; los vigentes se consultan en *Usage* del
panel.

## Cambiar los límites de un bucket

La migración crea los buckets con `ON CONFLICT DO NOTHING`. Por eso, si se vuelve a ejecutar,
no cambia los límites de un bucket que ya existe. Para cambiar un límite, hay que escribir una
migración nueva con un `UPDATE` sobre `storage.buckets`.
