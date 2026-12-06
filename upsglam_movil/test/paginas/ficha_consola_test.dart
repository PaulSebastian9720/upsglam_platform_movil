import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/procesamiento.dart';
import 'package:upsglam_movil/paginas/historial_detalle/componentes/ficha_consola.dart';
import 'package:upsglam_movil/tema/app_theme.dart';

import '../repositorios_falsos.dart';

/// Un procesamiento terminado con su ficha técnica de GPU.
Procesamiento _conFicha({int kernels = 2}) => Procesamiento(
  id: 'a',
  filtro: Filtro.laplaciano,
  estado: EstadoProcesamiento.lista,
  creado: DateTime(2026, 11, 28),
  parametros: const {'intensidad': 8},
  metricas: metricasDeEjemplo(kernels: kernels),
);

void main() {
  group('bloquesLlenos', () {
    // Las cifras de la ficha aprobada: 24 bloques, al menos uno si hubo algún
    // tiempo.
    test('reparte los 24 bloques según la parte del total', () {
      expect(bloquesLlenos(0.98, 12.99), 2);
      expect(bloquesLlenos(2.99, 12.99), 6);
      expect(bloquesLlenos(8.07, 12.99), 15);
      expect(bloquesLlenos(39.85, 57.23), 17);
      expect(bloquesLlenos(12.99, 57.23), 5);
      expect(bloquesLlenos(2394.65, 2451.88), 23);
    });

    test('un tiempo pequeño deja al menos un bloque', () {
      expect(bloquesLlenos(0.14, 57.23), 1);
      expect(bloquesLlenos(57.23, 2451.88), 1);
    });

    test('sin tiempo no hay bloques y nunca pasa de 24', () {
      expect(bloquesLlenos(0, 10), 0);
      expect(bloquesLlenos(5, 0), 0);
      expect(bloquesLlenos(50, 10), 24);
    });
  });

  group('FichaConsola.repartir', () {
    const sep = AppConsola.separacion;

    test('llena cada vista en orden y no parte ninguna caja', () {
      // Disponible 100: 40 + sep + 40 = 90 cabe; la tercera (30) no.
      final vistas = FichaConsola.repartir([40, 40, 30, 50], 100);
      expect(vistas, [
        [0, 1],
        [2, 3],
      ]);
    });

    test('una caja que no cabe junto a las anteriores abre otra vista', () {
      expect(FichaConsola.repartir([60, 60], 60 * 2 + sep - 0.5), [
        [0],
        [1],
      ]);
      expect(FichaConsola.repartir([60, 60], 60 * 2 + sep), [
        [0, 1],
      ]);
    });

    test('una caja más alta que la vista queda sola en la suya', () {
      expect(FichaConsola.repartir([30, 500, 30], 100), [
        [0],
        [1],
        [2],
      ]);
    });

    test('sin cajas no hay vistas', () {
      expect(FichaConsola.repartir([], 100), isEmpty);
    });

    test('cabenEnUna cuenta la separación entre cajas', () {
      expect(FichaConsola.cabenEnUna([40, 40], 80 + sep), isTrue);
      expect(FichaConsola.cabenEnUna([40, 40], 80 + sep - 1), isFalse);
      expect(FichaConsola.cabenEnUna([], 0), isTrue);
    });
  });

  group('FichaConsola.vistas', () {
    Future<List<Widget>> vistas(
      WidgetTester tester,
      Procesamiento p,
      Size area,
    ) async {
      late List<Widget> resultado;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              resultado = FichaConsola.vistas(context, p, area);
              return const SizedBox();
            },
          ),
        ),
      );
      return resultado;
    }

    testWidgets('con cifras se parte en varias vistas numeradas', (
      tester,
    ) async {
      final lista = await vistas(tester, _conFicha(), const Size(390, 468));
      expect(lista.length, greaterThan(1));
    });

    testWidgets('un área más baja necesita más vistas', (tester) async {
      final alta = await vistas(tester, _conFicha(), const Size(390, 900));
      final baja = await vistas(tester, _conFicha(), const Size(360, 432));
      expect(baja.length, greaterThan(alta.length));
    });

    testWidgets('con más kernels hay más alto que repartir', (tester) async {
      final dos = await vistas(tester, _conFicha(), const Size(360, 432));
      final cuatro = await vistas(
        tester,
        _conFicha(kernels: 4),
        const Size(360, 432),
      );
      expect(cuatro.length, greaterThanOrEqualTo(dos.length));
    });

    testWidgets('sin cifras es una sola vista, sin numerar', (tester) async {
      final lista = await vistas(
        tester,
        procesamientoLista('a'),
        const Size(390, 468),
      );
      expect(lista, hasLength(1));
      final falla = await vistas(
        tester,
        procesamientoFallo('f', filtro: Filtro.cromatica),
        const Size(360, 432),
      );
      expect(falla, hasLength(1));
    });

    testWidgets('si todo cabe en una vista, es una sola', (tester) async {
      final lista = await vistas(tester, _conFicha(), const Size(390, 3000));
      expect(lista, hasLength(1));
    });
  });
}
