import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/fallo_sesion.dart';
import 'package:upsglam_movil/repositorios/sesion_repositorio.dart';

enum ResultadoLogin { entro, credencialesIncorrectas, sinConexion, fallo }

class LoginController extends ChangeNotifier {
  LoginController(this._sesion);

  final SesionRepositorio _sesion;

  bool _cargando = false;
  bool get cargando => _cargando;

  bool _cerrado = false;

  /// Nulo si ya hay un intento en curso: un doble toque no envía dos veces.
  /// Al entrar, las rutas llevan a Inicio por sí solas.
  Future<ResultadoLogin?> entrar({
    required String correo,
    required String clave,
  }) async {
    if (_cargando) return null;
    _cargando = true;
    notifyListeners();
    try {
      await _sesion.iniciarSesion(correo: correo, clave: clave);
      return ResultadoLogin.entro;
    } on FalloSesion catch (e) {
      return switch (e.tipo) {
        TipoFalloSesion.credencialesIncorrectas =>
          ResultadoLogin.credencialesIncorrectas,
        TipoFalloSesion.sinConexion => ResultadoLogin.sinConexion,
        _ => ResultadoLogin.fallo,
      };
    } catch (_) {
      return ResultadoLogin.fallo;
    } finally {
      _cargando = false;
      // Al entrar, la página pudo cerrarse antes de terminar.
      if (!_cerrado) notifyListeners();
    }
  }

  @override
  void dispose() {
    _cerrado = true;
    super.dispose();
  }
}
