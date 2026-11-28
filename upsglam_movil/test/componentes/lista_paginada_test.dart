import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/componentes/lista_paginada.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/pagina.dart';

/// Páginas de números: el id de cada elemento es el número en texto.
Pagina<int> _pagina(List<int> elementos, {String? cursor}) => Pagina(
  elementos: elementos,
  siguienteCursor: cursor,
  hayMas: cursor != null,
);

void main() {
  late List<String?> pedidos;

  Future<void> abrir(
    WidgetTester tester,
    Future<Pagina<int>> Function(String? cursor) cargar,
  ) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListaPaginada<int>(
            cargarPagina: (cursor) {
              pedidos.add(cursor);
              return cargar(cursor);
            },
            id: (n) => '$n',
            construir: (_, n) => SizedBox(height: 100, child: Text('fila $n')),
            cargando: (_) => const Text('cargando'),
            vacia: (_) => const Text('vacía'),
            fallo: (_, reintentar) =>
                TextButton(onPressed: reintentar, child: const Text('falló')),
          ),
        ),
      ),
    );
  }

  setUp(() => pedidos = []);

  testWidgets(
    'pide la primera página sin cursor y muestra el estado de carga',
    (tester) async {
      final primera = Completer<Pagina<int>>();
      await abrir(tester, (_) => primera.future);
      expect(find.text('cargando'), findsOneWidget);
      primera.complete(_pagina([1, 2, 3], cursor: null));
      await tester.pumpAndSettle();
      expect(find.text('cargando'), findsNothing);
      expect(find.text('fila 1'), findsOneWidget);
      expect(pedidos.first, isNull);
    },
  );

  testWidgets('pide la siguiente página con el cursor, sin interpretarlo', (
    tester,
  ) async {
    await abrir(tester, (cursor) async {
      return switch (cursor) {
        null => _pagina([for (var i = 1; i <= 6; i++) i], cursor: 'AbC=='),
        'AbC==' => _pagina([7, 8], cursor: null),
        _ => fail('cursor inesperado $cursor'),
      };
    });
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(pedidos, [null, 'AbC==']);
    expect(find.text('fila 8'), findsOneWidget);
  });

  testWidgets('no pide más páginas cuando hayMas es falso', (tester) async {
    await abrir(tester, (_) async => _pagina([1, 2], cursor: null));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(pedidos, [null]);
  });

  testWidgets('no pide páginas en paralelo mientras hay una en curso', (
    tester,
  ) async {
    final segunda = Completer<Pagina<int>>();
    await abrir(tester, (cursor) {
      if (cursor == null) {
        return Future.value(
          _pagina([for (var i = 1; i <= 6; i++) i], cursor: 'c2'),
        );
      }
      return segunda.future;
    });
    // La primera página llena la pantalla y ya pide la segunda, que queda en
    // curso: el indicador de carga no deja que la animación se asiente.
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    // Varios desplazamientos al final mientras la segunda sigue en curso.
    for (var i = 0; i < 4; i++) {
      await tester.drag(find.byType(Scrollable), const Offset(0, -2000));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(pedidos, [null, 'c2']);
    segunda.complete(_pagina([7], cursor: null));
    await tester.pumpAndSettle();
    expect(pedidos, [null, 'c2']);
  });

  testWidgets('descarta los elementos repetidos por id', (tester) async {
    await abrir(
      tester,
      (cursor) async => cursor == null
          ? _pagina([1, 2, 3, 4, 5, 6], cursor: 'c2')
          : _pagina([6, 7], cursor: null),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.text('fila 6'), findsOneWidget);
    expect(find.text('fila 7'), findsOneWidget);
  });

  testWidgets('una página solo de repetidos pide la siguiente sin esperar', (
    tester,
  ) async {
    await abrir(
      tester,
      (cursor) async => switch (cursor) {
        null => _pagina([1, 2, 3, 4, 5, 6], cursor: 'c2'),
        'c2' => _pagina([5, 6], cursor: 'c3'),
        _ => _pagina([9], cursor: null),
      },
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(pedidos, [null, 'c2', 'c3']);
    expect(find.text('fila 9'), findsOneWidget);
  });

  testWidgets('un cursor que no avanza no provoca un bucle', (tester) async {
    await abrir(tester, (_) async => _pagina([1, 2], cursor: 'igual'));
    await tester.pumpAndSettle();
    expect(pedidos.length, lessThanOrEqualTo(2));
    expect(find.text('fila 2'), findsOneWidget);
  });

  testWidgets('sin elementos muestra el estado vacío', (tester) async {
    await abrir(tester, (_) async => _pagina([]));
    await tester.pumpAndSettle();
    expect(find.text('vacía'), findsOneWidget);
  });

  testWidgets('si falla la primera página se puede reintentar', (tester) async {
    var falla = true;
    await abrir(tester, (_) async {
      if (falla) throw const FalloApi(estado: 503);
      return _pagina([1]);
    });
    await tester.pumpAndSettle();
    expect(find.text('falló'), findsOneWidget);
    falla = false;
    await tester.tap(find.text('falló'));
    await tester.pumpAndSettle();
    expect(find.text('fila 1'), findsOneWidget);
    expect(pedidos, [null, null]);
  });

  testWidgets('si falla una página conserva lo cargado y reintenta esa', (
    tester,
  ) async {
    var falla = true;
    await abrir(tester, (cursor) async {
      if (cursor == null) {
        return _pagina([for (var i = 1; i <= 6; i++) i], cursor: 'c2');
      }
      if (falla) throw const FalloApi(estado: 503);
      return _pagina([7], cursor: null);
    });
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.text('Reintentar'), findsOneWidget);
    expect(find.text('fila 6'), findsOneWidget);
    falla = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Reintentar'), findsNothing);
    expect(find.text('fila 7'), findsOneWidget);
    expect(pedidos, [null, 'c2', 'c2']);
  });
}
