import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/config/politica_trafico.dart';
import 'package:upsglam_movil/config/restriccion_http.dart';

void main() {
  group('PoliticaTrafico con API_URL por http', () {
    final politica = PoliticaTrafico('http://192.168.1.50:8080/api');

    test('permite http hacia el host de API_URL', () {
      expect(
        politica.permite(Uri.parse('http://192.168.1.50:8080/api/x')),
        isTrue,
      );
      expect(politica.permite(Uri.parse('http://192.168.1.50/otra')), isTrue);
    });

    test('rechaza http hacia otro host', () {
      expect(politica.permite(Uri.parse('http://10.0.2.2:8080/api')), isFalse);
      expect(
        politica.permite(Uri.parse('http://192.168.1.51:8080/api')),
        isFalse,
      );
      expect(politica.permite(Uri.parse('http://example.com/a')), isFalse);
    });

    test('rechaza subdominios del host', () {
      final porNombre = PoliticaTrafico('http://servidor.local:8080/api');
      expect(porNombre.permite(Uri.parse('http://servidor.local/a')), isTrue);
      expect(
        porNombre.permite(Uri.parse('http://api.servidor.local/a')),
        isFalse,
      );
      expect(porNombre.permite(Uri.parse('http://local/a')), isFalse);
    });

    test('ignora las mayúsculas del esquema y del host', () {
      final porNombre = PoliticaTrafico('HTTP://Servidor.Local:8080/api');
      expect(porNombre.permite(Uri.parse('HTTP://SERVIDOR.LOCAL/a')), isTrue);
      expect(porNombre.permite(Uri.parse('HtTp://servidor.local/a')), isTrue);
      expect(porNombre.permite(Uri.parse('HTTP://Otro.Local/a')), isFalse);
    });

    test('permite https hacia cualquier host', () {
      expect(politica.permite(Uri.parse('https://example.com/a')), isTrue);
      expect(politica.permite(Uri.parse('HTTPS://10.0.2.2/a')), isTrue);
      expect(politica.permite(Uri.parse('https://192.168.1.50/a')), isTrue);
    });

    test('rechaza otros esquemas', () {
      expect(politica.permite(Uri.parse('ftp://192.168.1.50/a')), isFalse);
    });
  });

  group('PoliticaTrafico sin http en API_URL', () {
    for (final apiUrl in [
      '',
      '   ',
      'https://api.ejemplo.com/api',
      'no es una dirección',
      'http://',
    ]) {
      test('"$apiUrl" no permite ningún http', () {
        final politica = PoliticaTrafico(apiUrl);
        expect(politica.hostHttpPermitido, isNull);
        expect(politica.permite(Uri.parse('http://192.168.1.50/a')), isFalse);
        expect(
          politica.permite(Uri.parse('http://api.ejemplo.com/a')),
          isFalse,
        );
        expect(
          politica.permite(Uri.parse('https://api.ejemplo.com/a')),
          isTrue,
        );
      });
    }
  });

  group('RestriccionHttp', () {
    late HttpServer servidor;

    setUp(() async {
      servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      servidor.listen((peticion) {
        peticion.response
          ..write('ok')
          ..close();
      });
    });

    tearDown(() => servidor.close(force: true));

    Future<String> pedir(String url, PoliticaTrafico politica) {
      return HttpOverrides.runWithHttpOverrides(() async {
        final cliente = HttpClient();
        try {
          final peticion = await cliente.getUrl(Uri.parse(url));
          final respuesta = await peticion.close();
          return await respuesta
              .transform(const SystemEncoding().decoder)
              .join();
        } finally {
          cliente.close(force: true);
        }
      }, RestriccionHttp(politica));
    }

    test('deja pasar http hacia el host permitido', () async {
      final politica = PoliticaTrafico('http://127.0.0.1:1/api');
      expect(await pedir('http://127.0.0.1:${servidor.port}/', politica), 'ok');
    });

    test('rechaza http hacia otro host con un error claro', () async {
      final politica = PoliticaTrafico('http://192.168.1.50:8080/api');
      await expectLater(
        pedir('http://127.0.0.1:${servidor.port}/', politica),
        throwsA(
          isA<SocketException>().having(
            (e) => e.message,
            'mensaje',
            contains('127.0.0.1'),
          ),
        ),
      );
    });

    test('rechaza http cuando API_URL está vacía', () async {
      await expectLater(
        pedir('http://127.0.0.1:${servidor.port}/', PoliticaTrafico('')),
        throwsA(isA<SocketException>()),
      );
    });
  });
}
