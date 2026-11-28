import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/fallo_sesion.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';
import 'package:upsglam_movil/servicios/sesion/sesion_service.dart';

/// Única fuente del estado de la sesión: iniciar, crear la cuenta y cerrar.
class SesionRepositorio {
  SesionRepositorio(this._sesion, this._api);

  final SesionService _sesion;
  final ApiService _api;

  bool get haySesion => _sesion.haySesion;

  /// Verdadero con sesión y falso sin ella, cada vez que cambia.
  Stream<bool> get cambios => _sesion.cambios;

  /// Lanza [FalloSesion] si no se pudo entrar.
  Future<void> iniciarSesion({required String correo, required String clave}) =>
      _sesion.iniciarSesion(correo: correo, clave: clave);

  /// Comprueba antes que el usuario esté libre y crea la cuenta con nombre y
  /// usuario en sus metadatos. Lanza [FalloSesion] si no se pudo crear.
  Future<void> crearCuenta({
    required String nombre,
    required String usuario,
    required String correo,
    required String clave,
  }) async {
    if (!await _usuarioLibre(usuario)) {
      throw const FalloSesion(TipoFalloSesion.usuarioOcupado);
    }
    try {
      await _sesion.crearCuenta(
        nombre: nombre,
        usuario: usuario,
        correo: correo,
        clave: clave,
      );
    } on FalloSesion catch (e) {
      if (e.tipo != TipoFalloSesion.datosRechazados) rethrow;
      // Otra persona pudo tomar el usuario entre la comprobación y el alta.
      throw FalloSesion(
        await _usuarioLibre(usuario)
            ? TipoFalloSesion.otro
            : TipoFalloSesion.usuarioOcupado,
      );
    }
  }

  Future<void> cerrarSesion() => _sesion.cerrarSesion();

  Future<bool> _usuarioLibre(String usuario) async {
    try {
      final respuesta = await _api.get(
        '/usuarios/disponible',
        consulta: {'usuario': usuario.trim()},
        autenticada: false,
      );
      return respuesta is Map && respuesta['disponible'] == true;
    } on FalloApi catch (e) {
      throw FalloSesion(
        e.sinConexion ? TipoFalloSesion.sinConexion : TipoFalloSesion.otro,
      );
    }
  }
}
