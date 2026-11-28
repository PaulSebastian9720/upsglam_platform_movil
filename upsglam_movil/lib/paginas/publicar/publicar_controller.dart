import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/resultado_publicar.dart';
import 'package:upsglam_movil/repositorios/publicaciones_repositorio.dart';

class PublicarController extends ChangeNotifier {
  PublicarController(this._publicaciones, this.foto);

  final PublicacionesRepositorio _publicaciones;
  final Foto foto;

  bool _publicando = false;
  bool get publicando => _publicando;

  /// Publica el procesamiento del que sale la foto, con su texto. Un doble
  /// toque no publica dos veces: mientras hay una solicitud en curso devuelve
  /// nulo.
  Future<ResultadoPublicar?> publicar(String texto) async {
    if (_publicando) return null;
    final procesamientoId = foto.procesamientoId;
    // Sin filtro no hay procesamiento en el servidor y no hay qué publicar.
    if (procesamientoId == null) return ResultadoPublicar.fallo;
    _publicando = true;
    notifyListeners();
    try {
      await _publicaciones.publicar(
        procesamientoId: procesamientoId,
        texto: texto,
      );
      return ResultadoPublicar.publicada;
    } on FalloApi catch (e) {
      return ResultadoPublicar.deFallo(e);
    } catch (_) {
      return ResultadoPublicar.fallo;
    } finally {
      _publicando = false;
      notifyListeners();
    }
  }
}
