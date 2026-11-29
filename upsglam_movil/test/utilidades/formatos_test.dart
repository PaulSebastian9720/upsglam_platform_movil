import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/utilidades/formatos.dart';

void main() {
  group('Formatos.entero', () {
    test('separa los miles con un espacio que no se parte', () {
      expect(Formatos.entero(0), '0');
      expect(Formatos.entero(256), '256');
      expect(Formatos.entero(2664), '2 664');
      expect(Formatos.entero(673920), '673 920');
      expect(Formatos.entero(1363968), '1 363 968');
      expect(Formatos.entero(-1500), '-1 500');
    });
  });

  group('Formatos.ms', () {
    test('lleva dos decimales y coma', () {
      expect(Formatos.ms(0.98), '0,98');
      expect(Formatos.ms(4), '4,00');
      expect(Formatos.ms(12.987), '12,99');
      expect(Formatos.ms(2451.88), '2 451,88');
    });
  });

  group('Formatos.parametro', () {
    test('los números llevan coma y al menos un decimal', () {
      expect(Formatos.parametro(8), '8,0');
      expect(Formatos.parametro(1.0), '1,0');
      expect(Formatos.parametro(0.25), '0,25');
      expect(Formatos.parametro(1.5), '1,5');
    });

    test('el texto va tal cual', () {
      expect(Formatos.parametro('medio'), 'medio');
      expect(Formatos.parametro('ambas'), 'ambas');
    });
  });
}
