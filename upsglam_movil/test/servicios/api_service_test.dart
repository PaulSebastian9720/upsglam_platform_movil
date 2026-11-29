import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';

import 'sesion_service_falso.dart';

http.Response _json(int estado, Object cuerpo) => http.Response(
  jsonEncode(cuerpo),
  estado,
  headers: {'content-type': 'application/problem+json'},
);

void main() {
  late SesionServiceFalso sesion;
  late List<http.Request> pedidas;

  ApiService api(http.Response Function(http.Request) responder) {
    return ApiService(
      sesion,
      urlBase: 'http://servidor/api',
      cliente: MockClient((peticion) async {
        pedidas.add(peticion);
        return responder(peticion);
      }),
    );
  }

  Future<FalloApi> fallo(Future<Object?> Function() llamada) async {
    try {
      await llamada();
    } on FalloApi catch (e) {
      return e;
    }
    fail('Debía lanzar FalloApi');
  }

  setUp(() {
    sesion = SesionServiceFalso();
    pedidas = [];
  });

  group('envío', () {
    test('agrega el token como Bearer y devuelve el JSON', () async {
      final servicio = api((_) => _json(200, {'id': '1'}));
      final cuerpo = await servicio.get('/yo');
      expect(cuerpo, {'id': '1'});
      expect(pedidas.single.url.toString(), 'http://servidor/api/yo');
      expect(pedidas.single.headers['Authorization'], 'Bearer token-1');
    });

    test('una ruta pública no lleva el token', () async {
      final servicio = api((_) => _json(200, {'disponible': true}));
      await servicio.get(
        '/usuarios/disponible',
        consulta: {'usuario': 'ana_p'},
        autenticada: false,
      );
      expect(pedidas.single.headers.containsKey('Authorization'), isFalse);
      expect(pedidas.single.url.queryParameters, {'usuario': 'ana_p'});
    });

    test('envía el cuerpo como JSON', () async {
      final servicio = api((_) => _json(201, {'id': 'x'}));
      await servicio.post('/publicaciones', cuerpo: {'texto': 'hola ñandú'});
      final p = pedidas.single;
      expect(p.method, 'POST');
      expect(p.headers['Content-Type'], contains('application/json'));
      expect(jsonDecode(p.body), {'texto': 'hola ñandú'});
    });

    test('una respuesta sin cuerpo devuelve nulo', () async {
      final servicio = api((_) => http.Response('', 204));
      expect(await servicio.delete('/comentarios/1'), isNull);
      expect(pedidas.single.method, 'DELETE');
    });
  });

  group('errores', () {
    final alertas = {
      413: TipoAlerta.fotoMuyGrande,
      415: TipoAlerta.archivoNoValido,
      429: TipoAlerta.servidorOcupado,
      503: TipoAlerta.filtrosNoDisponibles,
    };
    for (final MapEntry(key: estado, value: alerta) in alertas.entries) {
      test('$estado se convierte en ${alerta.name}', () async {
        final servicio = api(
          (_) => _json(estado, {'codigo': 'cualquiera', 'detail': 'texto'}),
        );
        final e = await fallo(() => servicio.post('/procesamientos'));
        expect(e.estado, estado);
        expect(e.alerta, alerta);
        expect(e.campo, isNull);
      });
    }

    test('la alerta no depende del texto del error', () async {
      final servicio = api(
        (_) => _json(413, {'detail': 'La foto es muy pequeña', 'codigo': 'x'}),
      );
      final e = await fallo(() => servicio.post('/procesamientos'));
      expect(e.alerta, TipoAlerta.fotoMuyGrande);
    });

    for (final estado in [400, 422]) {
      test('$estado con campo es un error de campo', () async {
        final servicio = api(
          (_) => _json(estado, {
            'codigo': 'campo_invalido',
            'campo': 'descripcion',
          }),
        );
        final e = await fallo(() => servicio.patch('/yo', cuerpo: {'a': 1}));
        expect(e.campo, 'descripcion');
        expect(e.codigo, 'campo_invalido');
        expect(e.alerta, isNull);
      });
    }

    test('un cuerpo que no es JSON no rompe la conversión', () async {
      final servicio = api((_) => http.Response('<html>', 502));
      final e = await fallo(() => servicio.get('/yo'));
      expect(e.estado, 502);
      expect(e.codigo, isNull);
      expect(e.alerta, isNull);
    });

    test('sin red se convierte en sinConexion', () async {
      for (final error in [
        const SocketException('sin red'),
        http.ClientException('sin red'),
      ]) {
        final servicio = ApiService(
          sesion,
          urlBase: 'http://servidor/api',
          cliente: MockClient((_) async => throw error),
        );
        final e = await fallo(() => servicio.get('/yo'));
        expect(e.alerta, TipoAlerta.sinConexion);
        expect(e.sinConexion, isTrue);
      }
    });

    test('el tiempo agotado se convierte en sinConexion', () async {
      final servicio = ApiService(
        sesion,
        urlBase: 'http://servidor/api',
        espera: const Duration(milliseconds: 20),
        cliente: MockClient(
          (_) => Completer<http.Response>().future, // nunca responde
        ),
      );
      final e = await fallo(() => servicio.get('/yo'));
      expect(e.alerta, TipoAlerta.sinConexion);
    });
  });

  group('401', () {
    test('renueva la sesión una vez y repite la petición una vez', () async {
      var llamadas = 0;
      final servicio = api(
        (_) => ++llamadas == 1
            ? _json(401, {'codigo': 'no_autenticado'})
            : _json(200, {'ok': true}),
      );
      expect(await servicio.get('/yo'), {'ok': true});
      expect(sesion.renovaciones, 1);
      expect(sesion.cierres, 0);
      expect(pedidas, hasLength(2));
      expect(pedidas[0].headers['Authorization'], 'Bearer token-1');
      expect(pedidas[1].headers['Authorization'], 'Bearer token-2');
    });

    test('si vuelve a fallar cierra la sesión y no repite más', () async {
      final servicio = api((_) => _json(401, {'codigo': 'no_autenticado'}));
      final e = await fallo(() => servicio.get('/yo'));
      expect(e.estado, 401);
      expect(pedidas, hasLength(2));
      expect(sesion.renovaciones, 1);
      expect(sesion.cierres, 1);
    });

    test('si la renovación falla cierra la sesión sin repetir', () async {
      sesion.renovacionExitosa = false;
      final servicio = api((_) => _json(401, {'codigo': 'no_autenticado'}));
      final e = await fallo(() => servicio.get('/yo'));
      expect(e.estado, 401);
      expect(pedidas, hasLength(1));
      expect(sesion.renovaciones, 1);
      expect(sesion.cierres, 1);
    });

    test('una ruta pública no renueva ni cierra la sesión', () async {
      final servicio = api((_) => _json(401, {'codigo': 'no_autenticado'}));
      await fallo(
        () => servicio.get('/usuarios/disponible', autenticada: false),
      );
      expect(sesion.renovaciones, 0);
      expect(sesion.cierres, 0);
    });
  });

  group('subir', () {
    late Directory carpeta;
    late File archivo;

    setUp(() {
      carpeta = Directory.systemTemp.createTempSync('api_subir_prueba');
      archivo = File('${carpeta.path}/foto.webp')
        ..writeAsBytesSync(utf8.encode('RIFFxxxxWEBPcontenido'));
    });
    tearDown(() => carpeta.deleteSync(recursive: true));

    test('envía el archivo y las partes de texto como multipart', () async {
      final servicio = api((_) => _json(201, {'id': 'x'}));
      await servicio.subir(
        'POST',
        '/procesamientos',
        campo: 'imagen',
        archivo: archivo.path,
        campos: {'filtro': 'ups'},
      );
      final p = pedidas.single;
      expect(p.method, 'POST');
      expect(p.headers['content-type'], startsWith('multipart/form-data'));
      expect(p.headers['Authorization'], 'Bearer token-1');
      expect(p.body, contains('name="imagen"'));
      expect(p.body, contains('contenido'));
      expect(p.body, contains('name="filtro"'));
      expect(p.body, contains('\r\n\r\nups\r\n'));
    });

    test('sin partes de texto solo envía el archivo', () async {
      final servicio = api((_) => _json(200, {'id': 'x'}));
      await servicio.subir(
        'PUT',
        '/yo/avatar',
        campo: 'imagen',
        archivo: archivo.path,
      );
      expect(pedidas.single.body, isNot(contains('name="filtro"')));
    });
  });
  group('formulario', () {
    test('envía solo partes de texto como multipart, con el token', () async {
      final servicio = api((_) => _json(201, {'id': 'x'}));
      final cuerpo = await servicio.formulario(
        'POST',
        '/procesamientos',
        campos: {'filtro': 'ups', 'originalDe': 'p-1'},
      );
      expect(cuerpo, {'id': 'x'});
      final p = pedidas.single;
      expect(p.method, 'POST');
      expect(p.headers['content-type'], startsWith('multipart/form-data'));
      expect(p.headers['Authorization'], 'Bearer token-1');
      expect(p.body, contains('name="originalDe"'));
      expect(p.body, contains('\r\n\r\np-1\r\n'));
      expect(p.body, contains('\r\n\r\nups\r\n'));
      expect(p.body, isNot(contains('filename=')));
    });

    test('un error llega como FalloApi con su código', () async {
      final servicio = api(
        (_) => _json(409, {'codigo': 'procesamiento_en_curso'}),
      );
      final e = await fallo(
        () => servicio.formulario('POST', '/procesamientos', campos: {}),
      );
      expect(e.estado, 409);
      expect(e.codigo, 'procesamiento_en_curso');
    });
  });

  group('abrirEventos', () {
    late List<http.BaseRequest> abiertas;

    /// Un cliente que responde a cada petición con el estado y las líneas
    /// que indique [responder].
    ApiService flujo(
      ({int estado, String cuerpo}) Function(http.BaseRequest) responder,
    ) => ApiService(
      sesion,
      urlBase: 'http://servidor/api',
      cliente: MockClient.streaming((peticion, _) async {
        abiertas.add(peticion);
        final r = responder(peticion);
        return http.StreamedResponse(
          Stream.value(utf8.encode(r.cuerpo)),
          r.estado,
        );
      }),
    );

    setUp(() => abiertas = []);

    test('pide text/event-stream con el token y entrega las líneas', () async {
      final servicio = flujo(
        (_) => (estado: 200, cuerpo: ': conectado\r\n\r\nevent: me_gusta\n'),
      );
      final lineas = await (await servicio.abrirEventos('/eventos')).toList();
      expect(lineas, [': conectado', '', 'event: me_gusta']);
      final peticion = abiertas.single;
      expect(peticion.method, 'GET');
      expect(peticion.url.toString(), 'http://servidor/api/eventos');
      expect(peticion.headers['Authorization'], 'Bearer token-1');
      expect(peticion.headers['Accept'], 'text/event-stream');
    });

    test('un 401 renueva el token y repite la petición una vez', () async {
      final servicio = flujo(
        (peticion) => peticion.headers['Authorization'] == 'Bearer token-2'
            ? (estado: 200, cuerpo: ': conectado\n')
            : (estado: 401, cuerpo: '{"codigo": "no_autenticado"}'),
      );
      final lineas = await (await servicio.abrirEventos('/eventos')).toList();
      expect(lineas, [': conectado']);
      expect(abiertas, hasLength(2));
      expect(sesion.renovaciones, 1);
      expect(sesion.cierres, 0);
    });

    test('si el 401 se repite, cierra la sesión', () async {
      final servicio = flujo(
        (_) => (estado: 401, cuerpo: '{"codigo": "no_autenticado"}'),
      );
      final e = await fallo(() => servicio.abrirEventos('/eventos'));
      expect(e.estado, 401);
      expect(abiertas, hasLength(2));
      expect(sesion.cierres, 1);
    });

    test('un error del servidor llega como FalloApi con su código', () async {
      final servicio = flujo(
        (_) => (estado: 406, cuerpo: '{"codigo": "no_aceptable"}'),
      );
      final e = await fallo(() => servicio.abrirEventos('/eventos'));
      expect(e.estado, 406);
      expect(e.codigo, 'no_aceptable');
      expect(abiertas, hasLength(1));
    });

    test('sin conexión llega como FalloApi sin conexión', () async {
      final servicio = ApiService(
        sesion,
        urlBase: 'http://servidor/api',
        cliente: MockClient.streaming(
          (_, _) async => throw const SocketException('sin red'),
        ),
      );
      final e = await fallo(() => servicio.abrirEventos('/eventos'));
      expect(e.sinConexion, isTrue);
    });
  });
}
