import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/modelos/fallo_sesion.dart';
import 'package:upsglam_movil/paginas/configuracion/configuracion_controller.dart';
import 'package:upsglam_movil/paginas/login/login_controller.dart';
import 'package:upsglam_movil/paginas/registro/registro_controller.dart';

import '../sesion_falsa.dart';

void main() {
  late SesionFalsa sesion;
  setUp(() => sesion = SesionFalsa());

  group('LoginController', () {
    Future<ResultadoLogin?> entrar(LoginController c) =>
        c.entrar(correo: 'ana@correo.com', clave: 'Clave123!');

    test('entra y abre la sesión', () async {
      expect(await entrar(LoginController(sesion)), ResultadoLogin.entro);
      expect(sesion.haySesion, isTrue);
    });

    test('credenciales incorrectas', () async {
      sesion.fallo = const FalloSesion(TipoFalloSesion.credencialesIncorrectas);
      expect(
        await entrar(LoginController(sesion)),
        ResultadoLogin.credencialesIncorrectas,
      );
      expect(sesion.haySesion, isFalse);
    });

    test('sin conexión y otros fallos', () async {
      sesion.fallo = const FalloSesion(TipoFalloSesion.sinConexion);
      expect(await entrar(LoginController(sesion)), ResultadoLogin.sinConexion);
      sesion.fallo = const FalloSesion(TipoFalloSesion.otro);
      expect(await entrar(LoginController(sesion)), ResultadoLogin.fallo);
    });

    test('un doble toque no envía dos veces', () async {
      sesion.espera = Completer<void>();
      final c = LoginController(sesion);
      final primero = entrar(c);
      expect(c.cargando, isTrue);
      expect(await entrar(c), isNull);
      sesion.espera!.complete();
      expect(await primero, ResultadoLogin.entro);
      expect(c.cargando, isFalse);
      expect(sesion.intentos, 1);
    });
  });

  group('RegistroController', () {
    Future<ResultadoRegistro?> crear(RegistroController c) => c.crear(
      nombre: 'Ana Paz',
      usuario: 'ana_p',
      correo: 'ana@correo.com',
      clave: 'Clave123!',
    );

    test('crea la cuenta con nombre, usuario y correo', () async {
      expect(await crear(RegistroController(sesion)), ResultadoRegistro.creada);
      expect(sesion.ultimoNombre, 'Ana Paz');
      expect(sesion.ultimoUsuario, 'ana_p');
      expect(sesion.ultimoCorreo, 'ana@correo.com');
    });

    test('cada fallo tiene su resultado', () async {
      final casos = {
        TipoFalloSesion.correoExistente: ResultadoRegistro.correoExistente,
        TipoFalloSesion.usuarioOcupado: ResultadoRegistro.usuarioOcupado,
        TipoFalloSesion.sinConexion: ResultadoRegistro.sinConexion,
        TipoFalloSesion.otro: ResultadoRegistro.fallo,
      };
      for (final MapEntry(key: tipo, value: esperado) in casos.entries) {
        sesion.fallo = FalloSesion(tipo);
        expect(await crear(RegistroController(sesion)), esperado);
      }
    });

    test('un doble toque no envía dos veces', () async {
      sesion.espera = Completer<void>();
      final c = RegistroController(sesion);
      final primero = crear(c);
      expect(await crear(c), isNull);
      sesion.espera!.complete();
      expect(await primero, ResultadoRegistro.creada);
      expect(sesion.intentos, 1);
    });
  });

  group('ConfiguracionController', () {
    test('cerrar sesión la cierra una sola vez por toque', () async {
      sesion.conSesion = true;
      final c = ConfiguracionController(sesion);
      await Future.wait([c.cerrarSesion(), c.cerrarSesion()]);
      expect(sesion.cierres, 1);
      expect(sesion.haySesion, isFalse);
      expect(c.cerrando, isFalse);
    });
  });
}
