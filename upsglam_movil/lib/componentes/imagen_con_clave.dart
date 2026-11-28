import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Imagen de red cuya identidad en el caché de imágenes es [clave] y no la
/// dirección. Las direcciones del servidor llevan una firma que cambia en
/// cada consulta; la clave, la ruta estable del archivo, no cambia. Así una
/// foto ya descargada se reutiliza aunque llegue con otra firma.
@immutable
class ImagenConClave extends ImageProvider<ImagenConClave> {
  const ImagenConClave({required this.url, required this.clave});

  final String url;
  final String clave;

  @override
  Future<ImagenConClave> obtainKey(ImageConfiguration configuracion) =>
      SynchronousFuture<ImagenConClave>(this);

  @override
  ImageStreamCompleter loadImage(
    ImagenConClave key,
    ImageDecoderCallback decode,
  ) {
    final red = NetworkImage(url);
    return red.loadImage(red, decode);
  }

  @override
  bool operator ==(Object other) =>
      other is ImagenConClave && other.clave == clave;

  @override
  int get hashCode => clave.hashCode;

  @override
  String toString() => 'ImagenConClave($clave)';
}
