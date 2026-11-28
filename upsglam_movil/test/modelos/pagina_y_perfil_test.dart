import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/modelos/perfil.dart';

void main() {
  group('Perfil.deJson', () {
    test('lee todos los campos de la regla 08', () {
      final perfil = Perfil.deJson({
        'id': 'u1',
        'usuario': 'ana_p',
        'nombre': 'Ana Paz',
        'correo': 'ana@correo.com',
        'descripcion': 'Hola',
        'avatarUrl': 'http://x/a.webp',
        'publicaciones': 3,
        'meGusta': 9,
        'seguidores': 2,
        'loSigo': true,
      });
      expect(perfil.id, 'u1');
      expect(perfil.correo, 'ana@correo.com');
      expect(perfil.avatar, 'http://x/a.webp');
      expect(perfil.autor.avatar, 'http://x/a.webp');
      expect(perfil.publicaciones, 3);
      expect(perfil.meGusta, 9);
      expect(perfil.seguidores, 2);
      expect(perfil.loSigo, isTrue);
    });

    test('los datos opcionales toman su valor por defecto', () {
      final perfil = Perfil.deJson({'id': 'u1', 'usuario': 'ana_p'});
      expect(perfil.nombre, '');
      expect(perfil.correo, isNull);
      expect(perfil.avatar, isNull);
      expect(perfil.seguidores, 0);
      expect(perfil.loSigo, isFalse);
    });

    test('sin id o usuario, o sin objeto, lanza FormatException', () {
      expect(() => Perfil.deJson({'usuario': 'x'}), throwsFormatException);
      expect(() => Perfil.deJson({'id': 'x'}), throwsFormatException);
      expect(() => Perfil.deJson(null), throwsFormatException);
    });
  });

  group('Pagina.deJson', () {
    test('lee elementos, cursor y hayMas', () {
      final pagina = Pagina.deJson({
        'elementos': [1, 2],
        'siguienteCursor': 'abc',
        'hayMas': true,
      }, (e) => e as int);
      expect(pagina.elementos, [1, 2]);
      expect(pagina.siguienteCursor, 'abc');
      expect(pagina.hayMas, isTrue);
    });

    test('la última página no tiene cursor', () {
      final pagina = Pagina.deJson({
        'elementos': <Object>[],
        'siguienteCursor': null,
        'hayMas': false,
      }, (e) => e);
      expect(pagina.elementos, isEmpty);
      expect(pagina.siguienteCursor, isNull);
      expect(pagina.hayMas, isFalse);
    });

    test('una forma distinta lanza FormatException', () {
      expect(() => Pagina.deJson([], (e) => e), throwsFormatException);
      expect(
        () => Pagina.deJson({'hayMas': true}, (e) => e),
        throwsFormatException,
      );
    });
  });
}
