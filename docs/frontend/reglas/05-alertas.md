# Alertas

Todas las alertas se muestran con el componente `AppAlerta`. Ninguna otra parte de la aplicación abre diálogos.

- Cada alerta tiene un solo mensaje, sin subtítulo, con el icono en rojo (`rojoTexto`), fondo `superficie`, radio 20 y velo detrás.
- Tiene dos botones: la acción y Cancelar. La acción es amarilla, salvo cuando es destructiva, que es roja.
- La alerta se elige por tipo, no por texto. Los textos se definen solo dentro del componente.

| Tipo | Mensaje | Icono | Acción |
|---|---|---|---|
| archivoNoValido | Ese archivo no es una foto JPG, PNG o WEBP | alerta_archivo | Elegir otra |
| fotoMuyGrande | La foto es muy grande | alerta_tamano | Elegir otra |
| servidorOcupado | Hay mucha gente aplicando filtros | alerta_espera | Reintentar |
| filtrosNoDisponibles | Los filtros no están disponibles | alerta | Reintentar |
| sinConexion | No hay conexión | alerta | Reintentar |
| eliminarPublicacion | ¿Eliminar esta publicación? | eliminar | Eliminar |
| usarFotoPerfil | ¿Usar esta foto de perfil? | La vista previa de la foto | Usar foto |
| publicarFoto | ¿Publicar esta foto? | enviar | Publicar |

## Confirmaciones
Algunas alertas no avisan de un error, sino que piden confirmar una acción antes de ejecutarla. Usan el mismo componente y los mismos dos botones; si se elige Cancelar, no ocurre nada y se conserva lo que la persona había hecho.

- **Publicar.** Al pulsar Publicar, una vez superada la validación del texto, se muestra `publicarFoto`. Solo con Publicar se envía la publicación; con Cancelar se vuelve al formulario con el texto escrito. Si no hay conexión, se muestra `sinConexion` y Reintentar envía la misma publicación; si el servidor responde 409 `ya_publicado`, el aviso breve «Esta foto ya está publicada»; en otro caso, «No se pudo publicar».
- **Cambiar la foto de perfil.** Al elegir una foto de la galería, `usarFotoPerfil` muestra la foto recortada en círculo, con el tamaño y la forma que tendrá en Editar perfil (`AvatarUsuario` con `avatarEditar`), en lugar del icono. Solo con Usar foto se sube; con Cancelar se descarta la copia temporal y el avatar no cambia. Los errores de la subida (`fotoMuyGrande`, `archivoNoValido` y `sinConexion`) se muestran después, con sus propias alertas.
- Eliminar una publicación sigue pidiendo confirmación con `eliminarPublicacion`.

## Aplicar un filtro
Al tocar una rueda en Editar cuyo filtro aún no se aplicó a la foto, la solicitud se envía al servidor ([08](08-datos-y-cache.md#caché-de-la-edición)) y la rueda muestra el indicador de espera hasta que llega el resultado. Mientras tanto, Publicar queda inactivo y los demás toques sobre las ruedas no envían nada, de modo que un doble toque envía una sola solicitud. Si el servidor responde con error, la selección vuelve a la que había antes y se avisa así:

| Respuesta | Aviso | Acción |
|---|---|---|
| 429 | `servidorOcupado` | Reintentar repite la solicitud con la misma foto y el mismo filtro; Cancelar la deja sin enviar |
| 503 | `filtrosNoDisponibles` | Igual que el anterior |
| Sin red o tiempo agotado | `sinConexion` | Igual que el anterior |
| 415 | `archivoNoValido` | Elegir otra vuelve a la cámara |
| 413 | `fotoMuyGrande` | Elegir otra vuelve a la cámara |
| 409 con `procesamiento_en_curso` | Mensaje breve «Este filtro ya se está aplicando. Inténtalo en unos segundos», sin botones | |
| 422 con `imagen_muy_pequena` | Mensaje breve «La foto es muy pequeña para este filtro», sin botones | |
| Otros códigos | Mensaje breve «No se pudo aplicar el filtro», sin botones | |

En la página de una foto del historial, Reintentar de un filtro fallido baja la foto original del servidor y la envía de nuevo con el mismo filtro; si falla, muestra los mismos avisos. Guardar descarga el resultado y lo guarda en la galería del teléfono: sin conexión ofrece Reintentar con `sinConexion`; si la persona no da acceso a la galería, el mensaje breve «Permite el acceso a la galería para guardar la foto»; en otro caso, «No se pudo guardar la foto»; y al terminar, «Foto guardada en tu galería».

## De error a alerta
La conversión de errores en alertas se hace en un único lugar, `ApiService` (`servicios/api`), a partir de los códigos de respuesta del backend y nunca de sus textos. El servicio lanza un `FalloApi` con el código HTTP, el `codigo` del cuerpo, el `campo` (si lo hay) y el tipo de alerta correspondiente; el controlador lo recibe a través del repositorio y la página muestra la alerta con `AppAlerta`.

Códigos HTTP, según el [contrato del backend](../../backend/api.md):

| Respuesta | Tipo |
|---|---|
| 415 | archivoNoValido |
| 413 | fotoMuyGrande |
| 429 | servidorOcupado |
| 503 | filtrosNoDisponibles |
| Sin red o tiempo agotado | sinConexion |
| 401 | Ninguna; se gestiona en la [sesión](07-sesion-y-token.md) |
| 400 o 422 con `campo` | Error bajo ese campo |
| Otros códigos de error | Sin alerta definida; el controlador decide el aviso |

## Cuándo no usar alerta
- Dato mal escrito: se muestra el error bajo el campo.
- Filtro que falló en la página de una foto del historial: se indica en la miniatura del filtro, con un icono de alerta en rojo.
- Confirmación de una acción exitosa: se muestra un aviso breve, sin botones. No debe confundirse con la confirmación previa a una acción, que sí usa alerta (véase [Confirmaciones](#confirmaciones)).

## Comportamiento requerido
- No se muestran dos alertas al mismo tiempo.
- Después de esperar una respuesta, se comprueba que la pantalla siga abierta antes de mostrar la alerta.
- Reintentar no duplica la solicitud.
- La alerta de filtros conserva la foto y los ajustes elegidos.

