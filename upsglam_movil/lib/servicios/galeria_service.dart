import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';

import 'package:upsglam_movil/modelos/fallo_guardado.dart';

/// Envuelve la galería del teléfono: el selector de fotos, que no necesita
/// permisos, y el guardado de una foto, que lo pide si hace falta.
class GaleriaService {
  final _selector = ImagePicker();

  /// Ruta de una copia temporal, o nulo si la persona canceló.
  Future<String?> elegir() async =>
      (await _selector.pickImage(source: ImageSource.gallery))?.path;

  /// Guarda en la galería el archivo de [ruta], que debe terminar en su
  /// extensión (`.jpg`). Lanza [FalloGuardado] si no se pudo.
  Future<void> guardar(String ruta) async {
    try {
      await Gal.putImage(ruta);
    } on GalException catch (e) {
      throw FalloGuardado(
        sinPermiso: e.type == GalExceptionType.permissionDenied,
      );
    }
  }
}
