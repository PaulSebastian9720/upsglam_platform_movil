import 'dart:async';

import 'package:upsglam_movil/modelos/fallo_sesion.dart';
import 'package:upsglam_movil/repositorios/sesion_repositorio.dart';

/// Sesión en memoria para las pruebas de páginas y controladores.
class SesionFalsa implements SesionRepositorio {
  SesionFalsa({this.conSesion = false});

  bool conSesion;

  /// Si no es nulo, el siguiente intento de entrar o crear falla con él.
  FalloSesion? fallo;
  Completer<void>? espera;
  int intentos = 0;
  int cierres = 0;
  String? ultimoCorreo;
  String? ultimoUsuario;
  String? ultimoNombre;

  final _cambios = StreamController<bool>.broadcast();

  @override
  bool get haySesion => conSesion;

  @override
  Stream<bool> get cambios => _cambios.stream;

  void _abrir() {
    conSesion = true;
    _cambios.add(true);
  }

  @override
  Future<void> iniciarSesion({
    required String correo,
    required String clave,
  }) async {
    intentos++;
    ultimoCorreo = correo;
    await espera?.future;
    if (fallo != null) throw fallo!;
    _abrir();
  }

  @override
  Future<void> crearCuenta({
    required String nombre,
    required String usuario,
    required String correo,
    required String clave,
  }) async {
    intentos++;
    ultimoNombre = nombre;
    ultimoUsuario = usuario;
    ultimoCorreo = correo;
    await espera?.future;
    if (fallo != null) throw fallo!;
    _abrir();
  }

  @override
  Future<void> cerrarSesion() async {
    cierres++;
    conSesion = false;
    _cambios.add(false);
  }
}
