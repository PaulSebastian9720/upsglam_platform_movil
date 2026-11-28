import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/servicios/descarga_service.dart';

void main() {
  DescargaService servicio(
    Future<http.Response> Function(http.Request) responder, {
    Duration espera = const Duration(seconds: 5),
  }) => DescargaService(cliente: MockClient(responder), espera: espera);

  Future<FalloApi> falla(Future<Object?> Function() llamada) async {
    try {
      await llamada();
    } on FalloApi catch (e) {
      return e;
    }
    fail('Debía lanzar FalloApi');
  }

  test(
    'guarda la foto en un archivo temporal con la extensión pedida',
    () async {
      final peticiones = <http.Request>[];
      final s = servicio((p) async {
        peticiones.add(p);
        return http.Response('contenido', 200);
      });
      final ruta = await s.aArchivo(
        'http://servidor/r/1.jpg?firma=a',
        extension: 'jpg',
      );
      expect(ruta, endsWith('.jpg'));
      expect(File(ruta).readAsStringSync(), 'contenido');
      expect(peticiones.single.headers.containsKey('Authorization'), isFalse);
      await s.borrar(ruta);
      expect(File(ruta).existsSync(), isFalse);
      expect(File(ruta).parent.existsSync(), isFalse);
    },
  );

  test('borrar un archivo que ya no está no falla', () async {
    await servicio(
      (_) async => http.Response('x', 200),
    ).borrar('${Directory.systemTemp.path}/no_existe_upsglam/foto.jpg');
  });

  test('una respuesta de error llega como FalloApi con su código', () async {
    final e = await falla(
      () => servicio(
        (_) async => http.Response('', 403),
      ).aArchivo('http://servidor/x.jpg', extension: 'jpg'),
    );
    expect(e.estado, 403);
    expect(e.sinConexion, isFalse);
  });

  test('un cuerpo vacío no se guarda como foto', () async {
    final e = await falla(
      () => servicio(
        (_) async => http.Response('', 200),
      ).aArchivo('http://servidor/x.jpg', extension: 'jpg'),
    );
    expect(e.estado, 200);
  });

  test('sin red o con el tiempo agotado llega como sinConexion', () async {
    final sinRed = await falla(
      () => servicio(
        (_) async => throw const SocketException('x'),
      ).aArchivo('http://servidor/x.jpg', extension: 'jpg'),
    );
    expect(sinRed.sinConexion, isTrue);
    final lenta = await falla(
      () => servicio(
        (_) => Completer<http.Response>().future,
        espera: const Duration(milliseconds: 20),
      ).aArchivo('http://servidor/x.jpg', extension: 'jpg'),
    );
    expect(lenta.sinConexion, isTrue);
  });
}
