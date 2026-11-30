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

  group('recargar', () {
    testWidgets('descarta lo cargado y pide la primera página otra vez', (
      tester,
    ) async {
      final control = ControlListaPaginada();
      var version = 0;
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListaPaginada<int>(
              control: control,
              cargarPagina: (cursor) async {
                pedidos.add(cursor);
                return _pagina([version * 10 + 1, version * 10 + 2]);
              },
              id: (n) => '$n',
              construir: (_, n) => SizedBox(height: 50, child: Text('fila $n')),
              cargando: (_) => const Text('cargando'),
              vacia: (_) => const Text('vacía'),
              fallo: (_, reintentar) => const Text('falló'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('fila 1'), findsOneWidget);
      version = 1;
      control.recargar();
      await tester.pumpAndSettle();
      // El 1 y el 2 ya no están y el 11 no se descartó como repetido.
      expect(find.text('fila 1'), findsNothing);
      expect(find.text('fila 11'), findsOneWidget);
      expect(pedidos, [null, null]);
    });

    testWidgets('una página que llega tarde no estropea la lista nueva', (
      tester,
    ) async {
      final control = ControlListaPaginada();
      final lentas = <Completer<Pagina<int>>>[];
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListaPaginada<int>(
              control: control,
              cargarPagina: (cursor) {
                final c = Completer<Pagina<int>>();
                lentas.add(c);
                return c.future;
              },
              id: (n) => '$n',
              construir: (_, n) => SizedBox(height: 50, child: Text('fila $n')),
              cargando: (_) => const Text('cargando'),
              vacia: (_) => const Text('vacía'),
              fallo: (_, reintentar) => const Text('falló'),
            ),
          ),
        ),
      );
      await tester.pump();
      control.recargar();
      await tester.pump();
      expect(lentas, hasLength(2));
      // La primera respuesta llega después de recargar y se ignora; la
      // segunda, con los mismos elementos, se muestra completa.
      lentas[0].complete(_pagina([1, 2]));
      await tester.pump();
      lentas[1].complete(_pagina([1, 2]));
      await tester.pumpAndSettle();
      expect(find.text('fila 1'), findsOneWidget);
      expect(find.text('fila 2'), findsOneWidget);
    });

    testWidgets('sin la lista en pantalla, recargar no hace nada y termina '
        'de inmediato', (tester) async {
      await ControlListaPaginada().recargar();
    });

    Future<void> montarLenta(
      WidgetTester tester,
      ControlListaPaginada control,
      List<Completer<Pagina<int>>> lentas,
    ) async {
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListaPaginada<int>(
              control: control,
              cargarPagina: (cursor) {
                final c = Completer<Pagina<int>>();
                lentas.add(c);
                return c.future;
              },
              id: (n) => '$n',
              construir: (_, n) => SizedBox(height: 50, child: Text('fila $n')),
              cargando: (_) => const Text('cargando'),
              vacia: (_) => const Text('vacía'),
              fallo: (_, reintentar) => const Text('falló'),
            ),
          ),
        ),
      );
      await tester.pump();
      lentas.single.complete(_pagina([1, 2]));
      await tester.pump();
    }

    testWidgets('el futuro de recargar termina cuando llega la primera '
        'página', (tester) async {
      final control = ControlListaPaginada();
      final lentas = <Completer<Pagina<int>>>[];
      await montarLenta(tester, control, lentas);
      var terminada = false;
      unawaited(control.recargar().then((_) => terminada = true));
      await tester.pump();
      expect(lentas, hasLength(2));
      expect(terminada, isFalse);
      lentas[1].complete(_pagina([3]));
      await tester.pump();
      await tester.pump();
      expect(terminada, isTrue);
    });

    testWidgets('el futuro de recargar termina también si la primera página '
        'falla', (tester) async {
      final control = ControlListaPaginada();
      final lentas = <Completer<Pagina<int>>>[];
      await montarLenta(tester, control, lentas);
      var terminada = false;
      unawaited(control.recargar().then((_) => terminada = true));
      await tester.pump();
      lentas[1].completeError(const FalloApi(estado: 503));
      await tester.pump();
      await tester.pump();
      expect(terminada, isTrue);
      expect(find.text('falló'), findsOneWidget);
    });

    testWidgets('una recarga que se reemplaza o una lista que se cierra no '
        'deja nada esperando', (tester) async {
      final control = ControlListaPaginada();
      final lentas = <Completer<Pagina<int>>>[];
      await montarLenta(tester, control, lentas);
      var primera = false;
      var segunda = false;
      unawaited(control.recargar().then((_) => primera = true));
      await tester.pump();
      unawaited(control.recargar().then((_) => segunda = true));
      await tester.pump();
      expect(primera, isTrue); // la segunda la reemplazó
      expect(segunda, isFalse);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(segunda, isTrue); // la lista se cerró
    });
  });

  testWidgets('enSliver se usa dentro de un CustomScrollView', (tester) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              const SliverToBoxAdapter(child: Text('cabecera')),
              ListaPaginada<int>(
                enSliver: true,
                cargarPagina: (cursor) async {
                  pedidos.add(cursor);
                  return _pagina([1, 2, 3]);
                },
                id: (n) => '$n',
                construir: (_, n) =>
                    SizedBox(height: 50, child: Text('fila $n')),
                cargando: (_) => const Text('cargando'),
                vacia: (_) => const Text('vacía'),
                fallo: (_, reintentar) => const Text('falló'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('cabecera'), findsOneWidget);
    expect(find.text('fila 3'), findsOneWidget);
    expect(pedidos, [null]);
  });

  group('en cuadrícula', () {
    Future<void> abrirCuadricula(
      WidgetTester tester,
      Future<Pagina<int>> Function(String? cursor) cargar,
    ) async {
      tester.view.physicalSize = const Size(300, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                ListaPaginada<int>(
                  enSliver: true,
                  cuadricula: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisExtent: 100,
                  ),
                  cargarPagina: (cursor) {
                    pedidos.add(cursor);
                    return cargar(cursor);
                  },
                  id: (n) => '$n',
                  construir: (_, n) => Text('celda $n'),
                  cargando: (_) => const Text('cargando'),
                  vacia: (_) => const Text('vacía'),
                  fallo: (_, reintentar) => TextButton(
                    onPressed: reintentar,
                    child: const Text('falló'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('reparte los elementos en tres columnas', (tester) async {
      await abrirCuadricula(
        tester,
        (_) async => _pagina([1, 2, 3, 4, 5, 6, 7]),
      );
      final x = [
        for (var n = 1; n <= 4; n++) tester.getTopLeft(find.text('celda $n')),
      ];
      expect(x[0].dy, x[1].dy);
      expect(x[1].dy, x[2].dy);
      expect(x[3].dy, greaterThan(x[0].dy));
      expect(x[3].dx, x[0].dx);
    });

    testWidgets('pide la página siguiente con el cursor y no repite celdas', (
      tester,
    ) async {
      await abrirCuadricula(tester, (cursor) async {
        return switch (cursor) {
          null => _pagina([for (var i = 1; i <= 18; i++) i], cursor: 'dos'),
          'dos' => _pagina([for (var i = 16; i <= 24; i++) i]),
          _ => fail('cursor inesperado $cursor'),
        };
      });
      await tester.drag(find.byType(Scrollable), const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(pedidos, [null, 'dos']);
      expect(find.text('celda 24'), findsOneWidget);
      expect(find.text('celda 16'), findsOneWidget);
    });

    testWidgets('sin elementos muestra el estado vacío y si falla ofrece '
        'reintentar', (tester) async {
      var falla = true;
      await abrirCuadricula(tester, (_) async {
        if (falla) throw const FalloApi(estado: 500);
        return _pagina([]);
      });
      expect(find.text('falló'), findsOneWidget);
      falla = false;
      await tester.tap(find.text('falló'));
      await tester.pumpAndSettle();
      expect(find.text('vacía'), findsOneWidget);
    });
  });
}
