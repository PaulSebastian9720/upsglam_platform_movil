import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/modelos/cambio_publicacion.dart';
import 'package:upsglam_movil/modelos/comentario.dart';
import 'package:upsglam_movil/modelos/evento_tiempo_real.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/repositorios/publicaciones_repositorio.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';

import '../servicios/eventos_service_falso.dart';
import '../servicios/sesion_service_falso.dart';

Map<String, Object?> _publicacion(
  String id, {
  String texto = '',
  bool privada = false,
  int meGusta = 0,
  bool meGustaMio = false,
  int comentarios = 0,
}) => {
  'id': id,
  'autor': {'id': 'autor-1', 'usuario': 'ana_p', 'avatarUrl': null},
  'imagenUrl': 'http://servidor/r/$id.jpg?firma=a',
  'imagenClave': 'resultados/autor-1/$id.jpg',
  'filtro': 'ups',
  'texto': texto,
  'meGusta': meGusta,
  'meGustaMio': meGustaMio,
  'comentarios': comentarios,
  'privada': privada,
  'creada': '2026-11-28T15:04:05Z',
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

  PublicacionesRepositorio repositorio() => PublicacionesRepositorio(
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
    responder = (_) => _json(200, _publicacion('p1'));
  });

  group('publicar', () {
    test('envía procesamientoId, texto y privada con el token', () async {
      responder = (_) => _json(201, _publicacion('p1', texto: 'hola'));
      final publicada = await repositorio().publicar(
        procesamientoId: 'n1',
        texto: '  hola  ',
        privada: true,
      );
      final p = pedidas.single;
      expect(p.method, 'POST');
      expect(p.url.path, '/api/publicaciones');
      expect(p.headers['Authorization'], 'Bearer token-1');
      expect(jsonDecode(p.body), {
        'procesamientoId': 'n1',
        'texto': 'hola',
        'privada': true,
      });
      expect(publicada.id, 'p1');
      expect(publicada.texto, 'hola');
    });

    test('la publicación es pública si no se indica', () async {
      await repositorio().publicar(procesamientoId: 'n1', texto: '');
      expect(jsonDecode(pedidas.single.body)['privada'], isFalse);
    });

    test('avisa a quien escucha los cambios', () async {
      final repo = repositorio();
      var avisos = 0;
      repo.cambios.addListener(() => avisos++);
      await repo.publicar(procesamientoId: 'n1', texto: '');
      expect(avisos, 1);
    });

    test('ya publicada llega como 409 con su código', () async {
      responder = (_) => _json(409, {'codigo': 'ya_publicado'});
      final repo = repositorio();
      var avisos = 0;
      repo.cambios.addListener(() => avisos++);
      final e = await falla(
        () => repo.publicar(procesamientoId: 'n1', texto: ''),
      );
      expect(e.estado, 409);
      expect(e.codigo, 'ya_publicado');
      expect(avisos, 0);
    });

    test('un texto largo se muestra bajo el campo', () async {
      responder = (_) =>
          _json(422, {'codigo': 'campo_invalido', 'campo': 'texto'});
      final e = await falla(
        () => repositorio().publicar(procesamientoId: 'n1', texto: 'x'),
      );
      expect(e.estado, 422);
      expect(e.campo, 'texto');
    });

    test('sin conexión llega como sinConexion', () async {
      final repo = PublicacionesRepositorio(
        ApiService(
          sesion,
          urlBase: 'http://servidor/api',
          cliente: MockClient((_) async => throw http.ClientException('x')),
        ),
      );
      final e = await falla(
        () => repo.publicar(procesamientoId: 'n1', texto: ''),
      );
      expect(e.alerta, TipoAlerta.sinConexion);
    });
  });

  group('listas', () {
    Map<String, Object?> pagina(List<String> ids, {String? cursor}) => {
      'elementos': [for (final id in ids) _publicacion(id)],
      'siguienteCursor': cursor,
      'hayMas': cursor != null,
    };

    test('Inicio pide GET /publicaciones sin cursor la primera vez', () async {
      responder = (_) => _json(200, pagina(['a', 'b'], cursor: 'c2'));
      final lista = await repositorio().inicio();
      final p = pedidas.single;
      expect(p.method, 'GET');
      expect(p.url.path, '/api/publicaciones');
      expect(p.url.queryParameters, isEmpty);
      expect(lista.elementos.map((e) => e.id), ['a', 'b']);
      expect(lista.siguienteCursor, 'c2');
      expect(lista.hayMas, isTrue);
    });

    test('envía el cursor y el límite sin interpretarlos', () async {
      responder = (_) => _json(200, pagina([]));
      await repositorio().inicio(cursor: 'MjAyNn58YWJj==', limite: 10);
      expect(pedidas.single.url.queryParameters, {
        'cursor': 'MjAyNn58YWJj==',
        'limite': '10',
      });
    });

    test('las de un usuario piden su ruta', () async {
      responder = (_) => _json(200, pagina(['a']));
      final lista = await repositorio().deUsuario('u 1', cursor: 'c');
      expect(pedidas.single.url.path, '/api/usuarios/u%201/publicaciones');
      expect(pedidas.single.url.queryParameters, {'cursor': 'c'});
      expect(lista.elementos.single.autor.usuario, 'ana_p');
      expect(lista.hayMas, isFalse);
    });

    test('lee la imagen, su clave, el filtro y las cuentas', () async {
      responder = (_) => _json(
        200,
        pagina(['a'])
          ..['elementos'] = [
            _publicacion(
              'a',
              texto: 'hola',
              meGusta: 4,
              meGustaMio: true,
              comentarios: 2,
              privada: true,
            ),
          ],
      );
      final p = (await repositorio().inicio()).elementos.single;
      expect(p.imagen, 'http://servidor/r/a.jpg?firma=a');
      expect(p.imagenClave, 'resultados/autor-1/a.jpg');
      expect(p.filtro, Filtro.ups);
      expect(p.texto, 'hola');
      expect(p.meGusta, 4);
      expect(p.meGustaMio, isTrue);
      expect(p.comentarios, 2);
      expect(p.privada, isTrue);
      expect(p.creada.toUtc(), DateTime.utc(2026, 11, 28, 15, 4, 5));
    });

    test('un filtro desconocido es un error de formato', () {
      responder = (_) => _json(
        200,
        pagina(['a'])
          ..['elementos'] = [_publicacion('a')..['filtro'] = 'desconocido'],
      );
      expect(repositorio().inicio(), throwsFormatException);
    });

    test('un cursor inválido llega como 422', () async {
      responder = (_) => _json(422, {'codigo': 'campo_invalido'});
      final e = await falla(() => repositorio().inicio(cursor: 'x'));
      expect(e.estado, 422);
    });

    test('un usuario inexistente es un 404', () async {
      responder = (_) => _json(404, {'codigo': 'no_encontrado'});
      expect((await falla(() => repositorio().deUsuario('x'))).estado, 404);
    });
  });

  group('una publicación', () {
    test('pide GET /publicaciones/{id}', () async {
      final p = await repositorio().publicacion('p1');
      expect(pedidas.single.method, 'GET');
      expect(pedidas.single.url.path, '/api/publicaciones/p1');
      expect(p.id, 'p1');
    });

    test('una privada ajena es un 404', () async {
      responder = (_) => _json(404, {'codigo': 'no_encontrado'});
      expect((await falla(() => repositorio().publicacion('p1'))).estado, 404);
    });
  });

  group('me gusta', () {
    test('darlo envía PUT y lee el estado', () async {
      responder = (_) => _json(200, {
        'publicacionId': 'p1',
        'meGusta': 12,
        'meGustaMio': true,
      });
      final estado = await repositorio().meGusta('p1', darMeGusta: true);
      expect(pedidas.single.method, 'PUT');
      expect(pedidas.single.url.path, '/api/publicaciones/p1/me-gusta');
      expect(estado.publicacionId, 'p1');
      expect(estado.meGusta, 12);
      expect(estado.meGustaMio, isTrue);
    });

    test('quitarlo envía DELETE', () async {
      responder = (_) => _json(200, {
        'publicacionId': 'p1',
        'meGusta': 11,
        'meGustaMio': false,
      });
      final estado = await repositorio().meGusta('p1', darMeGusta: false);
      expect(pedidas.single.method, 'DELETE');
      expect(estado.meGusta, 11);
      expect(estado.meGustaMio, isFalse);
    });

    test('no avisa de cambios: ya se ven al instante', () async {
      responder = (_) =>
          _json(200, {'publicacionId': 'p1', 'meGusta': 1, 'meGustaMio': true});
      final repo = repositorio();
      var avisos = 0;
      repo.cambios.addListener(() => avisos++);
      await repo.meGusta('p1', darMeGusta: true);
      expect(avisos, 0);
    });

    test(
      'avisa por contadores cada me gusta confirmado, no los fallidos',
      () async {
        final repo = repositorio();
        final recibidos = <CambioPublicacion>[];
        repo.contadores.listen(recibidos.add);
        responder = (_) => _json(200, {
          'publicacionId': 'p1',
          'meGusta': 4,
          'meGustaMio': true,
        });
        await repo.meGusta('p1', darMeGusta: true);
        responder = (_) => _json(503, {'codigo': 'error_interno'});
        await falla(() => repo.meGusta('p1', darMeGusta: false));
        await Future<void>.delayed(Duration.zero);
        expect(recibidos, hasLength(1));
        expect(recibidos.single.publicacionId, 'p1');
        expect(recibidos.single.meGusta, 4);
        expect(recibidos.single.meGustaMio, isTrue);
        expect(recibidos.single.comentarios, isNull);
      },
    );

    test('una respuesta incompleta es un error de formato', () {
      responder = (_) => _json(200, {'publicacionId': 'p1'});
      expect(
        repositorio().meGusta('p1', darMeGusta: true),
        throwsFormatException,
      );
    });

    test('una publicación no visible es un 404', () async {
      responder = (_) => _json(404, {'codigo': 'no_encontrado'});
      final e = await falla(
        () => repositorio().meGusta('p1', darMeGusta: true),
      );
      expect(e.estado, 404);
    });
  });

  group('editar y eliminar', () {
    test('actualizar envía solo lo que cambia', () async {
      responder = (_) => _json(200, _publicacion('p1', texto: 'nuevo'));
      final repo = repositorio();
      var avisos = 0;
      repo.cambios.addListener(() => avisos++);
      final p = await repo.actualizar('p1', texto: ' nuevo ');
      expect(pedidas.single.method, 'PATCH');
      expect(pedidas.single.url.path, '/api/publicaciones/p1');
      expect(jsonDecode(pedidas.single.body), {'texto': 'nuevo'});
      expect(p.texto, 'nuevo');
      expect(avisos, 1);
    });

    test('un texto vacío se envía para borrar el anterior', () async {
      await repositorio().actualizar('p1', texto: '');
      expect(jsonDecode(pedidas.single.body), {'texto': ''});
    });

    test('la privacidad y el texto pueden ir juntos', () async {
      await repositorio().actualizar('p1', texto: 'a', privada: true);
      expect(jsonDecode(pedidas.single.body), {'texto': 'a', 'privada': true});
    });

    test('editar una pública ajena es un 403', () async {
      responder = (_) => _json(403, {'codigo': 'prohibido'});
      final e = await falla(() => repositorio().actualizar('p1', texto: 'x'));
      expect(e.estado, 403);
    });

    test('eliminar envía DELETE, acepta el 204 y avisa', () async {
      responder = (_) => http.Response('', 204);
      final repo = repositorio();
      var avisos = 0;
      repo.cambios.addListener(() => avisos++);
      await repo.eliminar('p1');
      expect(pedidas.single.method, 'DELETE');
      expect(pedidas.single.url.path, '/api/publicaciones/p1');
      expect(avisos, 1);
    });

    test('eliminar una ajena es un 403 y no avisa', () async {
      responder = (_) => _json(403, {'codigo': 'prohibido'});
      final repo = repositorio();
      var avisos = 0;
      repo.cambios.addListener(() => avisos++);
      expect((await falla(() => repo.eliminar('p1'))).estado, 403);
      expect(avisos, 0);
    });
  });
  group('tiempo real', () {
    late EventosServiceFalso eventos;
    late PublicacionesRepositorio repo;
    late List<CambioPublicacion> recibidos;

    setUp(() {
      eventos = EventosServiceFalso();
      repo = PublicacionesRepositorio(
        ApiService(
          sesion,
          urlBase: 'http://servidor/api',
          cliente: MockClient((_) async => http.Response('', 500)),
        ),
        eventos: eventos,
      );
      recibidos = [];
      repo.contadores.listen(recibidos.add);
    });

    Future<void> pasar() => Future<void>.delayed(Duration.zero);

    test('un me gusta remoto trae el total y no dice si es mío', () async {
      eventos.emitir(const MeGustaRemoto('p1', 12));
      await pasar();
      expect(recibidos.single.publicacionId, 'p1');
      expect(recibidos.single.meGusta, 12);
      expect(recibidos.single.meGustaMio, isNull);
      expect(recibidos.single.comentarios, isNull);
    });

    test(
      'un comentario nuevo o eliminado trae el total de comentarios',
      () async {
        eventos.emitir(
          ComentarioNuevoRemoto(
            'p1',
            5,
            Comentario.deJson({
              'id': 'c1',
              'autor': {'id': 'a1', 'usuario': 'ana_p'},
              'texto': 'Hola',
              'creado': '2026-11-28T15:04:05Z',
            }, publicacionId: 'p1'),
          ),
        );
        eventos.emitir(const ComentarioEliminadoRemoto('p1', 4, 'c1'));
        await pasar();
        expect(recibidos.map((c) => c.comentarios), [5, 4]);
        expect(recibidos.every((c) => c.meGusta == null), isTrue);
      },
    );

    test('una publicación nueva sale por su propio flujo, no por los '
        'contadores', () async {
      final nuevas = <PublicacionNuevaRemota>[];
      repo.nuevas.listen(nuevas.add);
      eventos.emitir(const PublicacionNuevaRemota('p9', 'u2'));
      await pasar();
      expect(nuevas.single.publicacionId, 'p9');
      expect(nuevas.single.autorId, 'u2');
      expect(recibidos, isEmpty);
    });

    test('reenvía el aviso de reconexión', () async {
      var avisos = 0;
      repo.reconectado.listen((_) => avisos++);
      eventos.reconectar();
      await pasar();
      expect(avisos, 1);
    });

    test('sin servicio de eventos no hay nada que escuchar', () async {
      final sola = PublicacionesRepositorio(
        ApiService(sesion, urlBase: 'http://servidor/api'),
      );
      expect(await sola.reconectado.isEmpty, isTrue);
    });
  });
}
