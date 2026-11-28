import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:upsglam_movil/modelos/fallo_sesion.dart';
import 'package:upsglam_movil/repositorios/sesion_repositorio.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';

import '../servicios/sesion_service_falso.dart';

void main() {
  late SesionServiceFalso sesion;
  late List<bool> disponibles;
  late List<http.Request> pedidas;
  late bool sinRed;

  SesionRepositorio repositorio() => SesionRepositorio(
    sesion,
    ApiService(
      sesion,
      urlBase: 'http://servidor/api',
      cliente: MockClient((peticion) async {
        pedidas.add(peticion);
        if (sinRed) throw http.ClientException('sin red');
        final disponible = disponibles.length > 1
            ? disponibles.removeAt(0)
            : disponibles.first;
        return http.Response(
          jsonEncode({'usuario': 'ana', 'disponible': disponible}),
          200,
        );
      }),
    ),
  );

  Future<FalloSesion> falla(Future<void> Function() llamada) async {
    try {
      await llamada();
    } on FalloSesion catch (e) {
      return e;
    }
    fail('Debía lanzar FalloSesion');
  }

  Future<void> crear(SesionRepositorio r) => r.crearCuenta(
    nombre: 'Ana Paz',
    usuario: 'ana_p',
    correo: 'Ana@Correo.com',
    clave: 'Clave123!',
  );

  setUp(() {
    sesion = SesionServiceFalso()..tokenActual = null;
    disponibles = [true];
    pedidas = [];
    sinRed = false;
  });

  test('crear cuenta consulta antes si el usuario está libre', () async {
    await crear(repositorio());
    expect(pedidas.single.url.path, '/api/usuarios/disponible');
    expect(pedidas.single.url.queryParameters, {'usuario': 'ana_p'});
    expect(pedidas.single.headers.containsKey('Authorization'), isFalse);
    expect(sesion.altas.single['usuario'], 'ana_p');
    expect(sesion.altas.single['nombre'], 'Ana Paz');
  });

  test('un usuario ocupado no crea la cuenta', () async {
    disponibles = [false];
    final e = await falla(() => crear(repositorio()));
    expect(e.tipo, TipoFalloSesion.usuarioOcupado);
    expect(sesion.altas, isEmpty);
  });

  test('un correo existente llega como correoExistente', () async {
    sesion.fallo = const FalloSesion(TipoFalloSesion.correoExistente);
    final e = await falla(() => crear(repositorio()));
    expect(e.tipo, TipoFalloSesion.correoExistente);
  });

  test(
    'si el alta es rechazada y el usuario ya no está libre, es ocupado',
    () async {
      disponibles = [true, false];
      sesion.fallo = const FalloSesion(TipoFalloSesion.datosRechazados);
      final e = await falla(() => crear(repositorio()));
      expect(e.tipo, TipoFalloSesion.usuarioOcupado);
    },
  );

  test('si el alta es rechazada y el usuario sigue libre, es otro', () async {
    sesion.fallo = const FalloSesion(TipoFalloSesion.datosRechazados);
    final e = await falla(() => crear(repositorio()));
    expect(e.tipo, TipoFalloSesion.otro);
  });

  test('sin red al comprobar el usuario es sinConexion', () async {
    sinRed = true;
    final e = await falla(() => crear(repositorio()));
    expect(e.tipo, TipoFalloSesion.sinConexion);
    expect(sesion.altas, isEmpty);
  });

  test('iniciar sesión deja pasar el fallo de credenciales', () async {
    sesion.fallo = const FalloSesion(TipoFalloSesion.credencialesIncorrectas);
    final e = await falla(
      () => repositorio().iniciarSesion(correo: 'a@b.co', clave: 'x'),
    );
    expect(e.tipo, TipoFalloSesion.credencialesIncorrectas);
  });

  test('cerrar sesión la cierra en el servicio', () async {
    await repositorio().cerrarSesion();
    expect(sesion.cierres, 1);
  });
}
