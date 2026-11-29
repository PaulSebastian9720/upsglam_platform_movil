import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:upsglam_movil/modelos/evento_tiempo_real.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';
import 'package:upsglam_movil/servicios/eventos_service.dart';

import 'sesion_service_falso.dart';

/// Una conexión abierta por el servicio, controlada desde la prueba como si
/// fuera el servidor.
class _Conexion {
  _Conexion(this.peticion) {
    cuerpo = StreamController<List<int>>(onCancel: () => cancelada = true);
  }

  final http.BaseRequest peticion;
  late final StreamController<List<int>> cuerpo;
  bool cancelada = false;

  void enviar(String texto) => cuerpo.add(utf8.encode(texto));

  /// El servidor cierra la conexión.
  Future<void> cerrar() => cuerpo.close();
}

const _meGusta =
    'event: me_gusta\ndata: {"publicacionId": "p1", "meGusta": 12}\n\n';
const _comentarioNuevo =
    'event: comentario_nuevo\n'
    'data: {"publicacionId": "p1", "comentarios": 5, "comentario": '
    '{"id": "c1", "autor": {"id": "a1", "usuario": "ana_p", '
    '"avatarUrl": null}, "texto": "Hola", '
    '"creado": "2026-11-28T15:04:05Z"}}\n\n';
const _comentarioEliminado =
    'event: comentario_eliminado\n'
    'data: {"publicacionId": "p1", "comentarios": 4, "comentarioId": "c1"}\n\n';

void main() {
  late SesionServiceFalso sesion;
  late List<_Conexion> conexiones;

  /// Los estados HTTP con que responde cada conexión, en orden; sin más, 200.
  late List<int> estados;
  late List<int> esperas;
  late EventosService servicio;
  late List<EventoTiempoReal> recibidos;
  late int reconexiones;

  EventosService crear({Duration silencio = const Duration(seconds: 70)}) {
    final api = ApiService(
      sesion,
      urlBase: 'http://servidor/api',
      cliente: MockClient.streaming((peticion, _) async {
        final conexion = _Conexion(peticion);
        conexiones.add(conexion);
        final estado = estados.isEmpty ? 200 : estados.removeAt(0);
        if (estado != 200) {
          return http.StreamedResponse(
            Stream.value(utf8.encode('{"codigo": "no_autenticado"}')),
            estado,
          );
        }
        return http.StreamedResponse(conexion.cuerpo.stream, 200);
      }),
    );
    return EventosService(
      api,
      sesion,
      silencio: silencio,
      espera: (fallos) {
        esperas.add(fallos);
        return Duration.zero;
      },
    );
  }

  /// Deja correr los eventos pendientes hasta que se cumpla [condicion].
  Future<void> hasta(bool Function() condicion) async {
    for (var i = 0; i < 200 && !condicion(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(condicion(), isTrue, reason: 'No ocurrió lo esperado a tiempo');
  }

  setUp(() {
    sesion = SesionServiceFalso();
    conexiones = [];
    estados = [];
    esperas = [];
    recibidos = [];
    reconexiones = 0;
    servicio = crear();
    servicio.eventos.listen(recibidos.add);
    servicio.reconectado.listen((_) => reconexiones++);
  });

  tearDown(() => servicio.dispose());

  group('conexión', () {
    test('abre GET /eventos con el token como Bearer', () async {
      servicio.iniciar();
      await hasta(() => conexiones.isNotEmpty);
      final peticion = conexiones.single.peticion;
      expect(peticion.method, 'GET');
      expect(peticion.url.toString(), 'http://servidor/api/eventos');
      expect(peticion.headers['Authorization'], 'Bearer token-1');
      expect(peticion.headers['Accept'], 'text/event-stream');
    });

    test(
      'interpreta me_gusta, comentario_nuevo y comentario_eliminado',
      () async {
        servicio.iniciar();
        await hasta(() => conexiones.isNotEmpty);
        final conexion = conexiones.single
          ..enviar(': conectado\n\n')
          ..enviar(_meGusta)
          ..enviar(_comentarioNuevo)
          ..enviar(_comentarioEliminado);
        await hasta(() => recibidos.length == 3);

        final megusta = recibidos[0] as MeGustaRemoto;
        expect(megusta.publicacionId, 'p1');
        expect(megusta.meGusta, 12);
        final nuevo = recibidos[1] as ComentarioNuevoRemoto;
        expect(nuevo.comentarios, 5);
        expect(nuevo.comentario.id, 'c1');
        expect(nuevo.comentario.publicacionId, 'p1');
        expect(nuevo.comentario.texto, 'Hola');
        final eliminado = recibidos[2] as ComentarioEliminadoRemoto;
        expect(eliminado.comentarios, 4);
        expect(eliminado.comentarioId, 'c1');
        expect(conexion.cancelada, isFalse);
      },
    );

    test('une eventos partidos en varios trozos y acepta CRLF', () async {
      servicio.iniciar();
      await hasta(() => conexiones.isNotEmpty);
      final conexion = conexiones.single
        ..enviar('event: me_gu')
        ..enviar('sta\r\ndata: {"publicacionId": "p1", ')
        ..enviar('"meGusta": 3}\r\n\r\n');
      await hasta(() => recibidos.length == 1);
      expect((recibidos.single as MeGustaRemoto).meGusta, 3);
      expect(conexion.cancelada, isFalse);
    });

    test('ignora comentarios de mantenimiento, tipos desconocidos y datos '
        'mal formados', () async {
      servicio.iniciar();
      await hasta(() => conexiones.isNotEmpty);
      conexiones.single
        ..enviar(': mantenimiento\n\n')
        ..enviar('event: otro\ndata: {"publicacionId": "p1"}\n\n')
        ..enviar('event: me_gusta\ndata: no es json\n\n')
        ..enviar('event: me_gusta\ndata: {"publicacionId": "p1"}\n\n')
        ..enviar(_meGusta);
      await hasta(() => recibidos.isNotEmpty);
      expect(recibidos, hasLength(1));
      expect((recibidos.single as MeGustaRemoto).meGusta, 12);
    });
  });

  group('reconexión', () {
    test('reconecta tras un cierre y avisa una sola vez de la '
        'reconexión', () async {
      servicio.iniciar();
      await hasta(() => conexiones.isNotEmpty);
      conexiones.first.enviar(': conectado\n\n');
      await conexiones.first.cerrar();
      await hasta(() => conexiones.length == 2);
      expect(reconexiones, 0, reason: 'Aún no llegó ": conectado"');
      conexiones.last
        ..enviar(': conectado\n\n')
        ..enviar(_meGusta);
      await hasta(() => reconexiones == 1 && recibidos.length == 1);
      // La nueva conexión también entrega eventos.
      expect((recibidos.single as MeGustaRemoto).meGusta, 12);
      // Sin otro corte no hay otro aviso.
      conexiones.last.enviar(': mantenimiento\n\n');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(reconexiones, 1);
    });

    test('la primera conexión no avisa de reconexión', () async {
      servicio.iniciar();
      await hasta(() => conexiones.isNotEmpty);
      conexiones.single.enviar(': conectado\n\n');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(reconexiones, 0);
    });

    test('si la primera conexión falla, la que se logra sí avisa', () async {
      estados = [503];
      servicio.iniciar();
      await hasta(() => conexiones.length == 2);
      conexiones.last.enviar(': conectado\n\n');
      await hasta(() => reconexiones == 1);
    });

    test('la espera crece con cada fallo y vuelve a empezar al '
        'conectar', () async {
      estados = [503, 503, 503, 200, 200];
      servicio.iniciar();
      await hasta(() => conexiones.length == 4);
      conexiones.last.enviar(': conectado\n\n');
      await conexiones.last.cerrar();
      await hasta(() => conexiones.length == 5);
      expect(esperas, [0, 1, 2, 0]);
    });

    test('la espera por defecto crece hasta 30 segundos', () {
      expect(
        [
          for (var i = 0; i < 8; i++)
            EventosService.esperaCreciente(i).inSeconds,
        ],
        [1, 2, 4, 8, 16, 30, 30, 30],
      );
    });

    test('una conexión en silencio se da por perdida y se reabre', () async {
      await servicio.dispose();
      servicio = crear(silencio: const Duration(milliseconds: 40));
      servicio.iniciar();
      await hasta(() => conexiones.isNotEmpty);
      conexiones.first.enviar(': conectado\n\n');
      await hasta(() => conexiones.length == 2);
      expect(conexiones.first.cancelada, isTrue);
    });

    test('un 401 renueva el token y repite la petición una vez', () async {
      estados = [401, 200];
      servicio.iniciar();
      await hasta(() => conexiones.length == 2);
      expect(sesion.renovaciones, 1);
      expect(
        conexiones.last.peticion.headers['Authorization'],
        'Bearer token-2',
      );
      expect(sesion.cierres, 0);
    });

    test('si no se puede renovar la sesión se cierra y no reconecta', () async {
      sesion.renovacionExitosa = false;
      estados = [401];
      servicio
        ..vincular()
        ..iniciar();
      await hasta(() => sesion.cierres == 1);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(conexiones, hasLength(1));
      expect(servicio.activo, isFalse);
    });
  });

  group('sesión', () {
    test('no abre la conexión sin sesión; la abre al iniciar sesión', () async {
      sesion.tokenActual = null;
      servicio.vincular();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(conexiones, isEmpty);
      expect(servicio.activo, isFalse);

      sesion.emitir(haySesion: true);
      await hasta(() => conexiones.length == 1);
      expect(servicio.activo, isTrue);
    });

    test('con sesión al vincular, abre la conexión', () async {
      servicio.vincular();
      await hasta(() => conexiones.length == 1);
    });

    test('al cerrar sesión cierra la conexión y no reconecta', () async {
      servicio.vincular();
      await hasta(() => conexiones.length == 1);
      conexiones.single.enviar(': conectado\n\n');

      await sesion.cerrarSesion();
      await hasta(() => conexiones.single.cancelada);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(conexiones, hasLength(1));
      expect(servicio.activo, isFalse);
    });

    test('al cerrar sesión durante la espera para reconectar, no '
        'reconecta', () async {
      await servicio.dispose();
      final lento = EventosService(
        ApiService(
          sesion,
          urlBase: 'http://servidor/api',
          cliente: MockClient.streaming((peticion, _) async {
            conexiones.add(_Conexion(peticion));
            return http.StreamedResponse(const Stream.empty(), 200);
          }),
        ),
        sesion,
        espera: (_) => const Duration(hours: 1),
      );
      addTearDown(lento.dispose);
      lento.vincular();
      await hasta(() => conexiones.length == 1);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await sesion.cerrarSesion();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(conexiones, hasLength(1));
      expect(lento.activo, isFalse);
    });

    test('detener cierra la conexión y se puede volver a iniciar', () async {
      servicio.iniciar();
      await hasta(() => conexiones.length == 1);
      servicio.detener();
      await hasta(() => conexiones.first.cancelada);

      servicio.iniciar();
      await hasta(() => conexiones.length == 2);
      expect(conexiones.last.cancelada, isFalse);
    });
  });
}
