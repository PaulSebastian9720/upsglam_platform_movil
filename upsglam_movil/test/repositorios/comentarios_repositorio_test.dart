import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:upsglam_movil/modelos/evento_tiempo_real.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/repositorios/comentarios_repositorio.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';

import '../servicios/eventos_service_falso.dart';
import '../servicios/sesion_service_falso.dart';

Map<String, Object?> _comentario(String id, {String texto = 'Muy buena'}) => {
  'id': id,
  'autor': {'id': 'autor-1', 'usuario': 'ana_p', 'avatarUrl': null},
  'texto': texto,
  'creado': '2026-11-28T15:04:05Z',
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

  ComentariosRepositorio repositorio() => ComentariosRepositorio(
    ApiService(
      sesion,
      urlBase: 'http://servidor/api',
      cliente: MockClient((peticion) async {
        pedidas.add(peticion);
        return responder(peticion);
      }),
    ),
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
    sesion = SesionServiceFalso();
    pedidas = [];
    responder = (_) => _json(200, {
      'elementos': [_comentario('c1'), _comentario('c2')],
      'siguienteCursor': 'cursor-2',
      'hayMas': true,
    });
  });

  group('leer', () {
    test('pide la primera página sin cursor y la lee en orden', () async {
      final pagina = await repositorio().dePublicacion('p1');
      final p = pedidas.single;
      expect(p.method, 'GET');
      expect(p.url.path, '/api/publicaciones/p1/comentarios');
      expect(p.url.queryParameters, isEmpty);
      expect(pagina.elementos.map((c) => c.id), ['c1', 'c2']);
      expect(pagina.siguienteCursor, 'cursor-2');
      expect(pagina.hayMas, isTrue);
    });

    test('cada comentario conoce su publicación y su autor', () async {
      final c = (await repositorio().dePublicacion('p1')).elementos.first;
      expect(c.publicacionId, 'p1');
      expect(c.autor.usuario, 'ana_p');
      expect(c.autor.avatar, isNull);
      expect(c.texto, 'Muy buena');
      expect(c.creado.toUtc(), DateTime.utc(2026, 11, 28, 15, 4, 5));
    });

    test('envía el cursor y el límite sin interpretarlos', () async {
      await repositorio().dePublicacion('p1', cursor: 'AbC==', limite: 20);
      expect(pedidas.single.url.queryParameters, {
        'cursor': 'AbC==',
        'limite': '20',
      });
    });

    test('una publicación sin comentarios devuelve la lista vacía', () async {
      responder = (_) => _json(200, {
        'elementos': <Object>[],
        'siguienteCursor': null,
        'hayMas': false,
      });
      final pagina = await repositorio().dePublicacion('p1');
      expect(pagina.elementos, isEmpty);
      expect(pagina.hayMas, isFalse);
    });

    test('una publicación no visible es un 404', () async {
      responder = (_) => _json(404, {'codigo': 'no_encontrado'});
      final e = await falla(() => repositorio().dePublicacion('p1'));
      expect(e.estado, 404);
    });

    test('un comentario sin texto es un error de formato', () {
      responder = (_) => _json(200, {
        'elementos': [
          {'id': 'c1'},
        ],
        'hayMas': false,
      });
      expect(repositorio().dePublicacion('p1'), throwsFormatException);
    });
  });

  group('comentar', () {
    test(
      'envía el texto sin espacios exteriores y lee el comentario',
      () async {
        responder = (_) => _json(201, _comentario('c9', texto: 'hola'));
        final c = await repositorio().comentar('p1', '  hola  ');
        final p = pedidas.single;
        expect(p.method, 'POST');
        expect(p.url.path, '/api/publicaciones/p1/comentarios');
        expect(jsonDecode(p.body), {'texto': 'hola'});
        expect(c.id, 'c9');
        expect(c.publicacionId, 'p1');
        expect(c.texto, 'hola');
      },
    );

    test('un texto largo se muestra bajo el campo', () async {
      responder = (_) =>
          _json(422, {'codigo': 'campo_invalido', 'campo': 'texto'});
      final e = await falla(() => repositorio().comentar('p1', 'x'));
      expect(e.estado, 422);
      expect(e.campo, 'texto');
    });

    test('una publicación que ya no es visible es un 404', () async {
      responder = (_) => _json(404, {'codigo': 'no_encontrado'});
      expect(
        (await falla(() => repositorio().comentar('p1', 'x'))).estado,
        404,
      );
    });

    test('un 5xx llega como FalloApi', () async {
      responder = (_) => _json(500, {'codigo': 'error_interno'});
      expect(
        (await falla(() => repositorio().comentar('p1', 'x'))).estado,
        500,
      );
    });
  });

  group('eliminar', () {
    test('envía DELETE a /comentarios/{id} y acepta el 204', () async {
      responder = (_) => http.Response('', 204);
      await repositorio().eliminar('c1');
      expect(pedidas.single.method, 'DELETE');
      expect(pedidas.single.url.path, '/api/comentarios/c1');
    });

    test('el de otra persona es un 403', () async {
      responder = (_) => _json(403, {'codigo': 'prohibido'});
      expect((await falla(() => repositorio().eliminar('c1'))).estado, 403);
    });

    test('uno que ya no existe es un 404', () async {
      responder = (_) => _json(404, {'codigo': 'no_encontrado'});
      expect((await falla(() => repositorio().eliminar('c1'))).estado, 404);
    });
  });
  group('tiempo real', () {
    late EventosServiceFalso eventos;
    late ComentariosRepositorio repo;

    setUp(() {
      eventos = EventosServiceFalso();
      repo = ComentariosRepositorio(
        ApiService(
          sesion,
          urlBase: 'http://servidor/api',
          cliente: MockClient((_) async => http.Response('', 500)),
        ),
        eventos: eventos,
      );
    });

    Future<void> pasar() => Future<void>.delayed(Duration.zero);

    test(
      'entrega los comentarios nuevos y eliminados, no los me gusta',
      () async {
        final recibidos = <EventoComentario>[];
        repo.eventos.listen(recibidos.add);
        eventos.emitir(const MeGustaRemoto('p1', 3));
        eventos.emitir(const ComentarioEliminadoRemoto('p1', 1, 'c1'));
        await pasar();
        expect(recibidos, hasLength(1));
        expect(recibidos.single, isA<ComentarioEliminadoRemoto>());
        expect(recibidos.single.comentarios, 1);
      },
    );

    test('reenvía el aviso de reconexión', () async {
      var avisos = 0;
      repo.reconectado.listen((_) => avisos++);
      eventos.reconectar();
      await pasar();
      expect(avisos, 1);
    });

    test('sin servicio de eventos no hay nada que escuchar', () async {
      final sola = ComentariosRepositorio(
        ApiService(sesion, urlBase: 'http://servidor/api'),
      );
      expect(await sola.eventos.isEmpty, isTrue);
      expect(await sola.reconectado.isEmpty, isTrue);
    });
  });
}
