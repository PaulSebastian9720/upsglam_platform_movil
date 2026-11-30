import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/modelos/cambio_publicacion.dart';
import 'package:upsglam_movil/modelos/estado_me_gusta.dart';
import 'package:upsglam_movil/modelos/evento_tiempo_real.dart';

import '../repositorios_falsos.dart';

void main() {
  group('EventoTiempoReal.deSse', () {
    test('lee un me gusta', () {
      final e = EventoTiempoReal.deSse(
        'me_gusta',
        '{"publicacionId": "p1", "meGusta": 12}',
      );
      expect(e, isA<MeGustaRemoto>());
      expect((e! as MeGustaRemoto).meGusta, 12);
      expect(e.publicacionId, 'p1');
    });

    test('lee un comentario nuevo con la publicación a la que pertenece', () {
      final e =
          EventoTiempoReal.deSse(
                'comentario_nuevo',
                '{"publicacionId": "p1", "comentarios": 5, "comentario": '
                    '{"id": "c1", "autor": {"id": "a1", "usuario": "ana_p"}, '
                    '"texto": "Hola", "creado": "2026-11-28T15:04:05Z"}}',
              )!
              as ComentarioNuevoRemoto;
      expect(e.comentarios, 5);
      expect(e.comentario.id, 'c1');
      expect(e.comentario.publicacionId, 'p1');
      expect(e.comentario.autor.usuario, 'ana_p');
    });

    test('lee un comentario eliminado', () {
      final e =
          EventoTiempoReal.deSse(
                'comentario_eliminado',
                '{"publicacionId": "p1", "comentarios": 4, "comentarioId": "c1"}',
              )!
              as ComentarioEliminadoRemoto;
      expect(e.comentarios, 4);
      expect(e.comentarioId, 'c1');
    });

    test('lee una publicación nueva con su autor', () {
      final e =
          EventoTiempoReal.deSse(
                'publicacion_nueva',
                '{"publicacionId": "p9", "autorId": "u2"}',
              )!
              as PublicacionNuevaRemota;
      expect(e.publicacionId, 'p9');
      expect(e.autorId, 'u2');
    });

    test('una publicación nueva sin autor o sin id es un evento mal '
        'formado', () {
      expect(
        () => EventoTiempoReal.deSse(
          'publicacion_nueva',
          '{"publicacionId": "p9"}',
        ),
        throwsFormatException,
      );
      expect(
        () => EventoTiempoReal.deSse('publicacion_nueva', '{"autorId": "u2"}'),
        throwsFormatException,
      );
      expect(
        () => EventoTiempoReal.deSse(
          'publicacion_nueva',
          '{"publicacionId": "p9", "autorId": 7}',
        ),
        throwsFormatException,
      );
    });

    test('un tipo desconocido se ignora', () {
      expect(EventoTiempoReal.deSse('otro', 'no importa'), isNull);
      expect(EventoTiempoReal.deSse('message', '{}'), isNull);
    });

    test('los datos incompletos o mal formados lanzan FormatException', () {
      void falla(String tipo, String datos) => expect(
        () => EventoTiempoReal.deSse(tipo, datos),
        throwsFormatException,
        reason: '$tipo $datos',
      );
      falla('me_gusta', 'no es json');
      falla('me_gusta', '[]');
      falla('me_gusta', '{"meGusta": 1}');
      falla('me_gusta', '{"publicacionId": "p1", "meGusta": "1"}');
      falla('comentario_nuevo', '{"publicacionId": "p1", "comentarios": 1}');
      falla(
        'comentario_nuevo',
        '{"publicacionId": "p1", "comentarios": 1, "comentario": {"id": "c"}}',
      );
      falla(
        'comentario_eliminado',
        '{"publicacionId": "p1", "comentarios": 1}',
      );
    });
  });

  group('CambioPublicacion', () {
    test('aplicar cambia solo lo que trae', () {
      final p = publicacionDe(
        'p1',
        meGusta: 3,
        meGustaMio: true,
        comentarios: 2,
      );
      final cambiada = const CambioPublicacion(
        publicacionId: 'p1',
        meGusta: 9,
      ).aplicar(p);
      expect(cambiada.meGusta, 9);
      expect(cambiada.meGustaMio, isTrue);
      expect(cambiada.comentarios, 2);
    });

    test('mezclar conserva lo anterior y deja encima lo nuevo', () {
      const antes = CambioPublicacion(
        publicacionId: 'p1',
        meGusta: 3,
        meGustaMio: true,
      );
      final despues = antes.mezclar(
        const CambioPublicacion(
          publicacionId: 'p1',
          meGusta: 4,
          comentarios: 1,
        ),
      );
      expect(despues.meGusta, 4);
      expect(despues.meGustaMio, isTrue);
      expect(despues.comentarios, 1);
    });

    test('deEstado copia el me gusta confirmado por el servidor', () {
      final c = CambioPublicacion.deEstado(
        const EstadoMeGusta(publicacionId: 'p1', meGusta: 2, meGustaMio: false),
      );
      expect(c.meGusta, 2);
      expect(c.meGustaMio, isFalse);
      expect(c.comentarios, isNull);
    });
  });
}
