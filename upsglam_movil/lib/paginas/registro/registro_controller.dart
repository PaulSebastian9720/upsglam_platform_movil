import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/fallo_sesion.dart';
import 'package:upsglam_movil/repositorios/sesion_repositorio.dart';

enum ResultadoRegistro {
  creada,
  correoExistente,
  usuarioOcupado,
  sinConexion,
  fallo,
}

class RegistroController extends ChangeNotifier {
  RegistroController(this._sesion);

  final SesionRepositorio _sesion;

  bool _cargando = false;
  bool get cargando => _cargando;

  bool _cerrado = false;

  /// Nulo si ya hay un intento en curso: un doble toque no envía dos veces.
  /// Al crearse la cuenta se abre la sesión y las rutas llevan a Inicio.
  Future<ResultadoRegistro?> crear({
    required String nombre,
    required String usuario,
    required String correo,
    required String clave,
  }) async {
    if (_cargando) return null;
    _cargando = true;
    notifyListeners();
    try {
      await _sesion.crearCuenta(
        nombre: nombre,
        usuario: usuario,
        correo: correo,
        clave: clave,
      );
      return ResultadoRegistro.creada;
    } on FalloSesion catch (e) {
      return switch (e.tipo) {
        TipoFalloSesion.correoExistente => ResultadoRegistro.correoExistente,
        TipoFalloSesion.usuarioOcupado => ResultadoRegistro.usuarioOcupado,
        TipoFalloSesion.sinConexion => ResultadoRegistro.sinConexion,
        _ => ResultadoRegistro.fallo,
      };
    } catch (_) {
      return ResultadoRegistro.fallo;
    } finally {
      _cargando = false;
      // Al crearse la cuenta, la página pudo cerrarse antes de terminar.
      if (!_cerrado) notifyListeners();
    }
  }

  @override
  void dispose() {
    _cerrado = true;
    super.dispose();
  }
}
