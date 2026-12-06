import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/modelos/autor.dart';
import 'package:upsglam_movil/modelos/comentario.dart';
import 'package:upsglam_movil/modelos/estado_me_gusta.dart';
import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';

Map<String, Object?> _publicacion() => {
  'id': 'p1',
  'autor': {'id': 'u1', 'usuario': 'ana_p', 'avatarUrl': 'http://s/a.webp'},
  'imagenUrl': 'http://s/r/p1.jpg?firma=1',
  'imagenClave': 'resultados/u1/p1.jpg',
  'filtro': 'cromatica',
  'texto': 'hola',
  'meGusta': 3,
  'meGustaMio': true,
  'comentarios': 2,
  'privada': true,
  'creada': '2026-11-28T15:04:05Z',
};

void main() {
  group('Publicacion.deJson', () {
    test('lee todos los campos del esquema', () {
      final p = Publicacion.deJson(_publicacion());
      expect(p.id, 'p1');
      expect(p.autor.usuario, 'ana_p');
      expect(p.autor.avatar, 'http://s/a.webp');
      expect(p.imagen, 'http://s/r/p1.jpg?firma=1');
      expect(p.imagenClave, 'resultados/u1/p1.jpg');
      expect(p.filtro, Filtro.cromatica);
      expect(p.texto, 'hola');
      expect(p.meGusta, 3);
      expect(p.meGustaMio, isTrue);
      expect(p.comentarios, 2);
      expect(p.privada, isTrue);
      expect(p.creada.toUtc(), DateTime.utc(2026, 11, 28, 15, 4, 5));
    });

    test('los campos opcionales toman su valor por defecto', () {
      final json = _publicacion()
        ..remove('imagenClave')
        ..remove('texto')
        ..remove('meGusta')
        ..remove('meGustaMio')
        ..remove('comentarios')
        ..remove('privada');
      final p = Publicacion.deJson(json);
      expect(p.imagenClave, isNull);
      expect(p.texto, '');
      expect(p.meGusta, 0);
      expect(p.meGustaMio, isFalse);
      expect(p.comentarios, 0);
      expect(p.privada, isFalse);
    });

    test('el autor sin avatar lo deja nulo', () {
      final json = _publicacion()
        ..['autor'] = {'id': 'u1', 'usuario': 'ana_p', 'avatarUrl': null};
      expect(Publicacion.deJson(json).autor.avatar, isNull);
    });

    for (final (campo, valor) in <(String, Object?)>[
      ('id', null),
      ('imagenUrl', 3),
      ('filtro', 'desconocido'),
      ('filtro', 'original'),
      ('creada', 'ayer'),
      ('creada', null),
      ('autor', null),
      ('autor', {'id': 'u1'}),
    ]) {
      test('un $campo inválido ($valor) es un error de formato', () {
        final json = _publicacion()..[campo] = valor;
        expect(() => Publicacion.deJson(json), throwsFormatException);
      });
    }

    test(
      'una publicación de antes con filtro sobel (retirado) se lee igual',
      () {
        final json = _publicacion()..['filtro'] = 'sobel';
        expect(Publicacion.deJson(json).filtro, Filtro.sobel);
      },
    );

    test('algo que no es un objeto es un error de formato', () {
      expect(() => Publicacion.deJson([]), throwsFormatException);
    });

    test('copyWith conserva la clave de la imagen', () {
      final p = Publicacion.deJson(_publicacion()).copyWith(meGusta: 9);
      expect(p.meGusta, 9);
      expect(p.imagenClave, 'resultados/u1/p1.jpg');
      expect(p.filtro, Filtro.cromatica);
    });
  });

  group('Comentario.deJson', () {
    test('lee el comentario y le pone la publicación', () {
      final c = Comentario.deJson({
        'id': 'c1',
        'autor': {'id': 'u1', 'usuario': 'ana_p'},
        'texto': 'Muy buena',
        'creado': '2026-11-28T15:04:05Z',
      }, publicacionId: 'p9');
      expect(c.id, 'c1');
      expect(c.publicacionId, 'p9');
      expect(c.autor, isA<Autor>());
      expect(c.autor.avatar, isNull);
      expect(c.texto, 'Muy buena');
    });

    for (final campo in ['id', 'texto', 'creado', 'autor']) {
      test('sin $campo es un error de formato', () {
        final json = <String, Object?>{
          'id': 'c1',
          'autor': {'id': 'u1', 'usuario': 'ana_p'},
          'texto': 'x',
          'creado': '2026-11-28T15:04:05Z',
        }..remove(campo);
        expect(
          () => Comentario.deJson(json, publicacionId: 'p'),
          throwsFormatException,
        );
      });
    }

    test('una fecha inválida es un error de formato', () {
      expect(
        () => Comentario.deJson({
          'id': 'c1',
          'autor': {'id': 'u1', 'usuario': 'a'},
          'texto': 'x',
          'creado': 'ayer',
        }, publicacionId: 'p'),
        throwsFormatException,
      );
    });
  });

  group('EstadoMeGusta.deJson', () {
    test('lee el total y si es mío', () {
      final e = EstadoMeGusta.deJson({
        'publicacionId': 'p1',
        'meGusta': 12,
        'meGustaMio': true,
      });
      expect(e.publicacionId, 'p1');
      expect(e.meGusta, 12);
      expect(e.meGustaMio, isTrue);
    });

    test('con datos incompletos o de otro tipo es un error de formato', () {
      expect(
        () => EstadoMeGusta.deJson({'publicacionId': 'p1', 'meGusta': '12'}),
        throwsFormatException,
      );
      expect(() => EstadoMeGusta.deJson(null), throwsFormatException);
    });
  });
}
