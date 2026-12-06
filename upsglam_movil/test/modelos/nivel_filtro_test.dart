import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/nivel_filtro.dart';

void main() {
  /// Palabra y valor enviado de cada nivel, por filtro.
  const esperados = {
    Filtro.nitidez: (
      'intensidad',
      {
        'Mínimo': '0.25',
        'Bajo': '0.5',
        'Medio': '1',
        'Fuerte': '1.5',
        'Máximo': '2',
      },
    ),
    Filtro.relieve: (
      'intensidad',
      {
        'Mínimo': '0.25',
        'Bajo': '0.5',
        'Medio': '1',
        'Fuerte': '1.5',
        'Máximo': '2',
      },
    ),
    Filtro.laplaciano: (
      'intensidad',
      {'Mínimo': '3', 'Bajo': '4', 'Medio': '6', 'Fuerte': '8', 'Máximo': '10'},
    ),
    Filtro.media: (
      'nivel',
      {'Bajo': 'bajo', 'Medio': 'medio', 'Fuerte': 'fuerte'},
    ),
    Filtro.cromatica: (
      'variante',
      {
        'Vertical': 'vertical',
        'Horizontal': 'horizontal',
        'Extremo': 'extremo',
      },
    ),
  };

  group('niveles de cada filtro', () {
    for (final MapEntry(key: filtro, value: (parametro, niveles))
        in esperados.entries) {
      test('${filtro.nombre} envía $parametro con su valor', () {
        expect(filtro.parametro, parametro);
        expect({for (final n in filtro.niveles) n.nombre: n.valor}, niveles);
        // El orden de la fila es el de la tabla.
        expect(
          filtro.niveles.map((n) => n.nombre).toList(),
          niveles.keys.toList(),
        );
        expect(filtro.niveles.every((n) => n.filtro == filtro), isTrue);
      });
    }

    test('Original y UPS no tienen niveles ni parámetro', () {
      for (final filtro in [Filtro.original, Filtro.ups]) {
        expect(filtro.niveles, isEmpty);
        expect(filtro.parametro, isNull);
      }
    });

    test(
      'Sobel está retirado pero se sigue reconociendo (fotos y publicaciones de antes)',
      () {
        expect(Filtro.sobel.seleccionable, isFalse);
        expect(Filtro.desdeCodigo('sobel'), Filtro.sobel);
        expect(Filtro.sobel.parametro, 'direccion');
        expect(
          Filtro.sobel.niveles.map((n) => n.nombre),
          ['Horizontal', 'Vertical', 'Ambas'],
        );
        expect(
          NivelFiltro.deParametros(Filtro.sobel, {
            'direccion': 'vertical',
          })?.nombre,
          'Vertical',
        );
      },
    );

    test('solo los filtros retirados quedan fuera de la rueda de Editar', () {
      expect(
        Filtro.values.where((f) => !f.seleccionable).toList(),
        [Filtro.sobel],
      );
    });

    test('los valores de intensidad están dentro del rango del servidor', () {
      for (final filtro in [Filtro.nitidez, Filtro.relieve]) {
        for (final n in filtro.niveles) {
          expect(double.parse(n.valor), inInclusiveRange(0, 2));
        }
      }
      for (final n in Filtro.laplaciano.niveles) {
        expect(double.parse(n.valor), inInclusiveRange(3, 10));
      }
    });

    test('Medio coincide con el valor por defecto del servidor', () {
      expect(Filtro.nitidez.niveles[2].valor, '1');
      expect(Filtro.relieve.niveles[2].valor, '1');
      expect(Filtro.laplaciano.niveles[2].valor, '6');
      expect(Filtro.media.niveles[1].valor, 'medio');
      expect(Filtro.cromatica.niveles[1].valor, 'horizontal');
    });
  });

  group('miniaturas de ejemplo', () {
    test('cada nivel tiene su miniatura WebP en los assets, con su 2.0x', () {
      for (final filtro in esperados.keys) {
        for (final nivel in filtro.niveles) {
          expect(nivel.muestra, endsWith('.webp'));
          expect(File(nivel.muestra).existsSync(), isTrue, reason: '$nivel');
          final doble = nivel.muestra.replaceFirstMapped(
            RegExp(r'/([^/]+)$'),
            (m) => '/2.0x/${m[1]}',
          );
          expect(File(doble).existsSync(), isTrue, reason: doble);
        }
      }
    });

    test('Media reutiliza las miniaturas de la carpeta de los filtros', () {
      expect(Filtro.media.niveles.map((n) => n.muestra), [
        'assets/imagenes/filtros/media_bajo.webp',
        'assets/imagenes/filtros/media_medio.webp',
        'assets/imagenes/filtros/media_fuerte.webp',
      ]);
    });

    test(
      'las miniaturas de los demás filtros están en la carpeta de niveles',
      () {
        expect(Filtro.laplaciano.niveles.map((n) => n.muestra), [
          'assets/imagenes/niveles/laplaciano_minimo.webp',
          'assets/imagenes/niveles/laplaciano_bajo.webp',
          'assets/imagenes/niveles/laplaciano_medio.webp',
          'assets/imagenes/niveles/laplaciano_fuerte.webp',
          'assets/imagenes/niveles/laplaciano_maximo.webp',
        ]);
        expect(
          Filtro.cromatica.niveles.map((n) => n.muestra).last,
          'assets/imagenes/niveles/cromatica_extremo.webp',
        );
      },
    );

    test('el texto para lectores de pantalla nombra el filtro y el nivel', () {
      expect(
        Filtro.laplaciano.niveles[3].descripcion,
        'Laplaciano, nivel Fuerte',
      );
    });
  });

  group('deParametros', () {
    test('reconoce el nivel que el servidor devolvió', () {
      expect(
        NivelFiltro.deParametros(Filtro.laplaciano, {'intensidad': 8})?.nombre,
        'Fuerte',
      );
      expect(
        NivelFiltro.deParametros(Filtro.laplaciano, {
          'intensidad': 8.0,
        })?.nombre,
        'Fuerte',
      );
      expect(
        NivelFiltro.deParametros(Filtro.nitidez, {'intensidad': 0.25})?.nombre,
        'Mínimo',
      );
      expect(
        NivelFiltro.deParametros(Filtro.nitidez, {'intensidad': 1})?.nombre,
        'Medio',
      );
      expect(
        NivelFiltro.deParametros(Filtro.media, {'nivel': 'fuerte'})?.nombre,
        'Fuerte',
      );
      expect(
        NivelFiltro.deParametros(Filtro.cromatica, {
          'variante': 'vertical',
        })?.nombre,
        'Vertical',
      );
    });

    test('un valor que no es un nivel, o un filtro sin niveles, no tiene', () {
      expect(
        NivelFiltro.deParametros(Filtro.relieve, {'intensidad': 0.7}),
        isNull,
      );
      expect(NivelFiltro.deParametros(Filtro.relieve, {}), isNull);
      expect(NivelFiltro.deParametros(Filtro.ups, {}), isNull);
      expect(
        NivelFiltro.deParametros(Filtro.media, {'nivel': 'enorme'}),
        isNull,
      );
    });
  });
}
