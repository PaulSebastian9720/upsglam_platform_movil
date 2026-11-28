import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/repositorios/sesion_repositorio.dart';

class ConfiguracionController extends ChangeNotifier {
  ConfiguracionController(this._sesion);

  final SesionRepositorio _sesion;

  bool _cerrando = false;
  bool get cerrando => _cerrando;

  bool _cerrado = false;

  /// Las rutas llevan a `/login` cuando la sesión se cierra. Un doble toque no
  /// la cierra dos veces.
  Future<void> cerrarSesion() async {
    if (_cerrando) return;
    _cerrando = true;
    notifyListeners();
    try {
      await _sesion.cerrarSesion();
    } finally {
      _cerrando = false;
      if (!_cerrado) notifyListeners();
    }
  }

  @override
  void dispose() {
    _cerrado = true;
    super.dispose();
  }
}
