import 'dart:async';

import 'package:upsglam_movil/modelos/fallo_sesion.dart';
import 'package:upsglam_movil/servicios/sesion/sesion_service.dart';

/// Servicio de sesión de pruebas: el token cambia al renovar.
class SesionServiceFalso implements SesionService {
  String? tokenActual = 'token-1';
  String tokenRenovado = 'token-2';
  bool renovacionExitosa = true;
  int renovaciones = 0;
  int cierres = 0;

  /// Si no es nulo, entrar y crear la cuenta fallan con él.
  FalloSesion? fallo;
  final altas = <Map<String, String>>[];

  @override
  bool get haySesion => tokenActual != null;

  /// Identificador de la cuenta con sesión.
  String usuario = 'usuario-1';

  @override
  String? get usuarioId => haySesion ? usuario : null;

  final _cambios = StreamController<bool>.broadcast();

  @override
  Stream<bool> get cambios => _cambios.stream;

  /// Simula que la sesión se abre o se cierra desde fuera.
  void emitir({required bool haySesion}) {
    tokenActual = haySesion ? 'token-1' : null;
    _cambios.add(haySesion);
  }

  @override
  Future<String?> token() async => tokenActual;

  @override
  Future<bool> renovar() async {
    renovaciones++;
    if (renovacionExitosa) tokenActual = tokenRenovado;
    return renovacionExitosa;
  }

  @override
  Future<void> iniciarSesion({
    required String correo,
    required String clave,
  }) async {
    if (fallo != null) throw fallo!;
    tokenActual = 'token-1';
  }

  @override
  Future<void> crearCuenta({
    required String nombre,
    required String usuario,
    required String correo,
    required String clave,
  }) async {
    altas.add({'nombre': nombre, 'usuario': usuario, 'correo': correo});
    if (fallo != null) throw fallo!;
    tokenActual = 'token-1';
  }

  @override
  Future<void> cerrarSesion() async {
    cierres++;
    tokenActual = null;
    _cambios.add(false);
  }
}
