import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/repositorios/seguidos_repositorio.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';

import '../servicios/sesion_service_falso.dart';

Map<String, Object?> _perfil(
  String id, {
  bool loSigo = false,
  int seguidores = 2,
}) => {
  'id': id,
  'usuario': 'u_$id',
  'nombre': 'Persona $id',
  'descripcion': '',
  'avatarUrl': null,
  'publicaciones': 3,
  'meGusta': 5,
  'seguidores': seguidores,
  'loSigo': loSigo,
};

http.Response _json(int estado, Object cuerpo) => http.Response(
  jsonEncode(cuerpo),
  estado,
  headers: {'content-type': 'application/json'},
);

void main() {
  late SesionServiceFalso sesion;
  late List<http.Request> pedidas;
  late http.Response Function(http.Request) responder;

  SeguidosRepositorio repositorio() => SeguidosRepositorio(
    ApiService(
      sesion,
      urlBase: 'http://servidor/api',
      cliente: MockClient((peticion) async {
        pedidas.add(peticion);
        return responder(peticion);
      }),
    ),
    sesion,
  );

  Future<FalloApi> falla(Future<Object?> Function() llamada) async {
    try {
      await llamada();
    } on FalloApi catch (e) {
      return e;
    }
    fail('Debía lanzar FalloApi');
  }

  setUp(() {
    sesion = SesionServiceFalso()..usuario = 'yo-id';
    pedidas = [];
    responder = (_) => _json(200, {
      'elementos': [_perfil('a'), _perfil('b', loSigo: true)],
      'siguienteCursor': 'cursor-2',
      'hayMas': true,
    });
  });

  group('seguidores', () {
    test('pide la lista del usuario de la sesión y lee la página', () async {
      final pagina = await repositorio().seguidores();
      final p = pedidas.single;
      expect(p.method, 'GET');
      expect(p.url.path, '/api/usuarios/yo-id/seguidores');
      expect(p.url.queryParameters, isEmpty);
      expect(pagina.elementos.map((e) => e.id), ['a', 'b']);
      expect(pagina.elementos[1].loSigo, isTrue);
      expect(pagina.elementos[0].avatar, isNull);
      expect(pagina.siguienteCursor, 'cursor-2');
      expect(pagina.hayMas, isTrue);
    });

    test('envía el cursor y el límite sin interpretarlos', () async {
      await repositorio().seguidores(cursor: 'MjAyNn58YWJj==', limite: 20);
      expect(pedidas.single.url.queryParameters, {
        'cursor': 'MjAyNn58YWJj==',
        'limite': '20',
      });
    });

    test('la última página no trae cursor', () async {
      responder = (_) => _json(200, {
        'elementos': <Object>[],
        'siguienteCursor': null,
        'hayMas': false,
      });
      final pagina = await repositorio().seguidores();
      expect(pagina.elementos, isEmpty);
      expect(pagina.siguienteCursor, isNull);
      expect(pagina.hayMas, isFalse);
    });

    test('una respuesta sin elementos es un error de formato', () {
      responder = (_) => _json(200, {'hayMas': false});
      expect(repositorio().seguidores(), throwsFormatException);
    });

    test('el error del backend llega como FalloApi', () async {
      responder = (_) => _json(403, {'codigo': 'prohibido'});
      final e = await falla(repositorio().seguidores);
      expect(e.estado, 403);
      expect(e.codigo, 'prohibido');
    });
  });

  group('seguidos', () {
    test('pide GET /yo/seguidos', () async {
      final pagina = await repositorio().seguidos(cursor: 'c', limite: 10);
      expect(pedidas.single.url.path, '/api/yo/seguidos');
      expect(pedidas.single.url.queryParameters, {
        'cursor': 'c',
        'limite': '10',
      });
      expect(pagina.elementos, hasLength(2));
    });

    test('todosLosSeguidos recorre las páginas una tras otra', () async {
      responder = (p) => p.url.queryParameters['cursor'] == null
          ? _json(200, {
              'elementos': [_perfil('a')],
              'siguienteCursor': 'c2',
              'hayMas': true,
            })
          : p.url.queryParameters['cursor'] == 'c2'
          ? _json(200, {
              'elementos': [_perfil('b')],
              'siguienteCursor': 'c3',
              'hayMas': true,
            })
          : _json(200, {
              'elementos': [_perfil('c')],
              'siguienteCursor': null,
              'hayMas': false,
            });
      final todos = await repositorio().todosLosSeguidos();
      expect(todos.map((e) => e.id), ['a', 'b', 'c']);
      expect(pedidas.map((p) => p.url.queryParameters['cursor']), [
        null,
        'c2',
        'c3',
      ]);
      expect(
        pedidas.every((p) => p.url.queryParameters['limite'] == '50'),
        isTrue,
      );
    });

    test('todosLosSeguidos propaga el fallo de una página', () async {
      responder = (_) => _json(503, {'codigo': 'error_interno'});
      expect((await falla(repositorio().todosLosSeguidos)).estado, 503);
    });
  });

  group('seguir y dejar de seguir', () {
    test(
      'seguir y dejar de seguir avisan a quien escucha los cambios',
      () async {
        responder = (_) => _json(200, _perfil('x'));
        final repo = repositorio();
        var avisos = 0;
        repo.cambios.addListener(() => avisos++);
        await repo.seguir('x');
        await repo.dejarDeSeguir('x');
        expect(avisos, 2);
      },
    );

    test('un seguimiento que falla no avisa', () async {
      responder = (_) => _json(404, {'codigo': 'no_encontrado'});
      final repo = repositorio();
      var avisos = 0;
      repo.cambios.addListener(() => avisos++);
      await falla(() => repo.seguir('x'));
      expect(avisos, 0);
    });

    test('seguir envía PUT y devuelve el perfil con loSigo', () async {
      responder = (_) =>
          _json(200, _perfil('otra', loSigo: true, seguidores: 3));
      final perfil = await repositorio().seguir('otra');
      expect(pedidas.single.method, 'PUT');
      expect(pedidas.single.url.path, '/api/usuarios/otra/seguir');
      expect(perfil.loSigo, isTrue);
      expect(perfil.seguidores, 3);
    });

    test('dejar de seguir envía DELETE', () async {
      responder = (_) => _json(200, _perfil('otra', seguidores: 2));
      final perfil = await repositorio().dejarDeSeguir('otra');
      expect(pedidas.single.method, 'DELETE');
      expect(pedidas.single.url.path, '/api/usuarios/otra/seguir');
      expect(perfil.loSigo, isFalse);
    });

    test('seguirse a sí mismo llega como error de campo', () async {
      responder = (_) =>
          _json(422, {'codigo': 'campo_invalido', 'campo': 'id'});
      final e = await falla(() => repositorio().seguir('yo-id'));
      expect(e.estado, 422);
      expect(e.campo, 'id');
    });

    test('un usuario inexistente es un 404', () async {
      responder = (_) => _json(404, {'codigo': 'no_encontrado'});
      expect((await falla(() => repositorio().seguir('x'))).estado, 404);
    });

    test('el 401 con renovación fallida cierra la sesión', () async {
      responder = (_) => _json(401, {'codigo': 'no_autenticado'});
      sesion.renovacionExitosa = false;
      final e = await falla(() => repositorio().seguir('otra'));
      expect(e.estado, 401);
      expect(sesion.cierres, 1);
    });
  });
}
