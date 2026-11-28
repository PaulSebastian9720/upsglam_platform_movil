import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/repositorios/sesion_repositorio.dart';

/// Avisa al router cada vez que la sesión se abre o se cierra, para que
/// redirija sin que ninguna página navegue por su cuenta.
class RefrescoSesion extends ChangeNotifier {
  RefrescoSesion(this._sesion) {
    _suscripcion = _sesion.cambios.listen((_) => notifyListeners());
  }

  final SesionRepositorio _sesion;
  late final StreamSubscription<bool> _suscripcion;

  bool get haySesion => _sesion.haySesion;

  @override
  void dispose() {
    unawaited(_suscripcion.cancel());
    super.dispose();
  }
}
