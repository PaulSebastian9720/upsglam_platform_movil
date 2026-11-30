import 'dart:async';

import 'package:flutter/cupertino.dart' show RefreshIndicatorMode;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:upsglam_movil/componentes/tarjeta_publicacion.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';
import 'package:upsglam_movil/paginas/inicio/aviso_publicaciones_nuevas.dart';
import 'package:upsglam_movil/paginas/inicio/indicador_recarga.dart';
import 'package:upsglam_movil/paginas/inicio/inicio_page.dart';
import 'package:upsglam_movil/repositorios/perfil_repositorio.dart';
import 'package:upsglam_movil/repositorios/publicaciones_repositorio.dart';
import 'package:upsglam_movil/repositorios/seguidos_repositorio.dart';
import 'package:upsglam_movil/tema/app_theme.dart';

import '../repositorios_falsos.dart';

List<Publicacion> _feed(int cuantas) => [
  for (var i = 0; i < cuantas; i++) publicacionDe('f$i', texto: 'Foto $i'),
];

void main() {
  late PublicacionesFalsas publicaciones;
  late PerfilesFalsos perfiles;
  late SeguidosFalsos seguidos;

  setUp(() {
    publicaciones = PublicacionesFalsas(publicaciones: _feed(25));
    perfiles = PerfilesFalsos();
    seguidos = SeguidosFalsos();
  });

  Future<void> abrir(WidgetTester tester, {ThemeData? tema}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<PublicacionesRepositorio>.value(value: publicaciones),
          Provider<PerfilRepositorio>.value(value: perfiles),
          Provider<SeguidosRepositorio>.value(value: seguidos),
        ],
        child: MaterialApp.router(
          theme: tema ?? AppTheme.oscuro,
          routerConfig: GoRouter(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const InicioPage()),
              GoRoute(
                path: '/otra',
                builder: (_, _) => const Scaffold(body: Text('Otra pantalla')),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> llegaNueva(
    WidgetTester tester,
    String id, {
    String autorId = 'otro-id',
  }) async {
    publicaciones.emitirNueva(id, autorId: autorId);
    await tester.pumpAndSettle();
  }

  final aviso = find.byType(AvisoPublicacionesNuevas);

  group('AvisoPublicacionesNuevas', () {
    Future<void> montar(
      WidgetTester tester,
      int cantidad, {
      VoidCallback? alPulsar,
      ThemeData? tema,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: tema ?? AppTheme.oscuro,
          home: Scaffold(
            body: Center(
              child: AvisoPublicacionesNuevas(
                cantidad: cantidad,
                alPulsar: alPulsar ?? () {},
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('con una publicación dice «1 publicación nueva»', (
      tester,
    ) async {
      await montar(tester, 1);
      expect(find.text('1 publicación nueva'), findsOneWidget);
    });

    testWidgets('con varias dice «N publicaciones nuevas»', (tester) async {
      await montar(tester, 3);
      expect(find.text('3 publicaciones nuevas'), findsOneWidget);
      await montar(tester, 12);
      expect(find.text('12 publicaciones nuevas'), findsOneWidget);
    });

    testWidgets('mide 44 de alto, con 20 de relleno a cada lado y sin '
        'icono', (tester) async {
      await montar(tester, 2);
      final caja = tester.getRect(aviso);
      expect(caja.height, 44);
      final texto = tester.getRect(find.text('2 publicaciones nuevas'));
      expect(texto.left - caja.left, 20);
      expect(caja.right - texto.right, 20);
      expect(
        find.descendant(of: aviso, matching: find.byType(Icon)),
        findsNothing,
      );
      expect(
        find.descendant(of: aviso, matching: find.byType(Image)),
        findsNothing,
      );
    });

    testWidgets(
      'usa los colores del tema: fondo, borde de 1, texto y anillo de '
      '4',
      (tester) async {
        await montar(tester, 2);
        final tema = AppTheme.oscuro;
        final material = tester.widget<Material>(
          find.descendant(of: aviso, matching: find.byType(Material)).first,
        );
        expect(material.color, tema.colorScheme.surfaceContainerHighest);
        final forma = material.shape! as StadiumBorder;
        expect(forma.side.color, tema.colorScheme.outline);
        expect(forma.side.width, 1);
        final texto = tester.widget<Text>(find.text('2 publicaciones nuevas'));
        expect(texto.style!.color, tema.colorScheme.onSurface);
        expect(texto.style!.fontSize, 15);
        expect(texto.style!.fontWeight, FontWeight.w600);
        expect(texto.style!.fontFamily, 'Figtree');
        final decoracion = tester.widget<DecoratedBox>(
          find.descendant(of: aviso, matching: find.byType(DecoratedBox)).first,
        );
        final sombra =
            (decoracion.decoration as ShapeDecoration).shadows!.single;
        expect(sombra.color, tema.scaffoldBackgroundColor);
        expect(sombra.spreadRadius, 4);
      },
    );

    testWidgets('los valores del modo oscuro son los del diseño', (
      tester,
    ) async {
      await montar(tester, 2);
      final material = tester.widget<Material>(
        find.descendant(of: aviso, matching: find.byType(Material)).first,
      );
      expect(material.color, const Color(0xFF2A2C33));
      expect(
        (material.shape! as StadiumBorder).side.color,
        const Color(0xFF5A5D67),
      );
      expect(
        tester.widget<Text>(find.text('2 publicaciones nuevas')).style!.color,
        const Color(0xFFF5F5F7),
      );
      expect(AppTheme.oscuro.scaffoldBackgroundColor, const Color(0xFF101114));
    });

    testWidgets('al tocarla avisa una vez', (tester) async {
      var toques = 0;
      await montar(tester, 1, alPulsar: () => toques++);
      await tester.tap(aviso);
      expect(toques, 1);
    });

    testWidgets('lo lee un lector de pantalla como un botón', (tester) async {
      final semantica = tester.ensureSemantics();
      await montar(tester, 2);
      expect(
        tester.getSemantics(aviso),
        matchesSemantics(
          label: 'Ver 2 publicaciones nuevas',
          isButton: true,
          hasTapAction: true,
        ),
      );
      semantica.dispose();
    });
  });

  group('Inicio con avisos de publicaciones nuevas', () {
    testWidgets('sin publicaciones nuevas no hay pastilla', (tester) async {
      await abrir(tester);
      expect(aviso, findsNothing);
    });

    testWidgets('aparece centrada, 128 sobre el borde inferior y con el '
        'número de publicaciones', (tester) async {
      await abrir(tester);
      await llegaNueva(tester, 'n1');
      expect(find.text('1 publicación nueva'), findsOneWidget);
      final caja = tester.getRect(aviso);
      expect(caja.center.dx, 195);
      expect(844 - caja.bottom, 128);
      expect(caja.height, 44);
    });

    testWidgets('el número sube con cada publicación y no cuenta repetidos', (
      tester,
    ) async {
      await abrir(tester);
      await llegaNueva(tester, 'n1');
      await llegaNueva(tester, 'n2');
      await llegaNueva(tester, 'n2');
      expect(find.text('2 publicaciones nuevas'), findsOneWidget);
      await llegaNueva(tester, 'n3', autorId: 'u7');
      expect(find.text('3 publicaciones nuevas'), findsOneWidget);
    });

    testWidgets('una publicación de mi propia cuenta no la muestra', (
      tester,
    ) async {
      await abrir(tester);
      await llegaNueva(tester, 'mia', autorId: perfiles.miId);
      expect(aviso, findsNothing);
    });

    testWidgets('no se agrega a la lista hasta tocar la pastilla', (
      tester,
    ) async {
      await abrir(tester);
      publicaciones.lista.insert(0, publicacionDe('n1', texto: 'Foto nueva'));
      await llegaNueva(tester, 'n1');
      expect(
        find.textContaining('Foto nueva', findRichText: true),
        findsNothing,
      );
      expect(publicaciones.paginasInicio, [null]);
    });

    testWidgets('al tocarla sube al tope, recarga y la pastilla '
        'desaparece', (tester) async {
      await abrir(tester);
      final lista = find.byType(Scrollable).first;
      await tester.drag(lista, const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(
        tester.state<ScrollableState>(lista).position.pixels,
        greaterThan(0),
      );
      publicaciones.lista.insert(0, publicacionDe('n1', texto: 'Foto nueva'));
      await llegaNueva(tester, 'n1');

      await tester.tap(aviso);
      await tester.pumpAndSettle();

      expect(tester.state<ScrollableState>(lista).position.pixels, 0);
      expect(publicaciones.paginasInicio.length, greaterThanOrEqualTo(2));
      expect(
        publicaciones.paginasInicio.sublist(
          publicaciones.paginasInicio.length - 1,
        ),
        [null],
      );
      expect(aviso, findsNothing);
      expect(
        find.textContaining('Foto nueva', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('volver a recibir uno tras recargar la muestra otra vez', (
      tester,
    ) async {
      await abrir(tester);
      await llegaNueva(tester, 'n1');
      await tester.tap(aviso);
      await tester.pumpAndSettle();
      await llegaNueva(tester, 'n2');
      expect(find.text('1 publicación nueva'), findsOneWidget);
    });

    testWidgets('al reconectar el tiempo real recarga y no deja pastilla '
        'fantasma', (tester) async {
      await abrir(tester);
      await llegaNueva(tester, 'n1');
      publicaciones.reconectar();
      await tester.pumpAndSettle();
      expect(aviso, findsNothing);
      expect(publicaciones.paginasInicio.length, 2);
    });

    testWidgets('lo pendiente espera en otra pantalla y la pastilla está al '
        'volver a Inicio', (tester) async {
      // Una pestaña es otra ruta dentro de la misma rama: Inicio sigue viva
      // pero tapada, y no dibuja nada fuera de su pantalla.
      await abrir(tester);
      final router = GoRouter.of(tester.element(find.byType(InicioPage)));
      unawaited(router.push('/otra'));
      await tester.pumpAndSettle();
      await llegaNueva(tester, 'n1');
      await llegaNueva(tester, 'n2');
      expect(find.text('Otra pantalla'), findsOneWidget);
      expect(find.textContaining('nueva'), findsNothing);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('2 publicaciones nuevas'), findsOneWidget);
    });
  });

  group('Inicio: deslizar hacia abajo para recargar', () {
    Future<void> jalar(WidgetTester tester, [double distancia = 420]) async {
      final gesto = await tester.startGesture(const Offset(195, 300));
      for (var i = 0; i < 10; i++) {
        await gesto.moveBy(Offset(0, distancia / 10));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesto.up();
      await tester.pump();
    }

    /// Deja correr el tiempo en pasos cortos, para que los resortes y los
    /// temporizadores avancen como en la pantalla.
    Future<void> avanzar(WidgetTester tester, Duration total) async {
      for (
        var t = Duration.zero;
        t < total;
        t += const Duration(milliseconds: 50)
      ) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    RefreshIndicatorMode? modo(WidgetTester tester) =>
        find.byType(IndicadorRecarga).evaluate().isEmpty
        ? null
        : tester.widget<IndicadorRecarga>(find.byType(IndicadorRecarga)).modo;

    testWidgets('jalar en el tope recarga la lista desde la primera '
        'página', (tester) async {
      await abrir(tester);
      await jalar(tester);
      await avanzar(tester, const Duration(seconds: 3));
      expect(publicaciones.paginasInicio, [null, null]);
    });

    testWidgets('el círculo gira, mide 44 y se ve al menos 2 segundos desde '
        'que se suelta', (tester) async {
      await abrir(tester);
      await jalar(tester);
      await avanzar(tester, const Duration(milliseconds: 100));
      expect(
        find.descendant(
          of: find.byType(IndicadorRecarga),
          matching: find.byType(RotationTransition),
        ),
        findsOneWidget,
      );
      expect(
        tester.getSize(
          find.descendant(
            of: find.byType(IndicadorRecarga),
            matching: find.byType(Container),
          ),
        ),
        const Size(44, 44),
      );
      // La lista ya se recargó, pero el círculo sigue a la vista.
      expect(publicaciones.paginasInicio, [null, null]);
      await avanzar(tester, const Duration(milliseconds: 1800));
      expect(find.byType(IndicadorRecarga), findsOneWidget);
      // Cumplidos los 2 s, la lista sube y el círculo se va.
      await avanzar(tester, const Duration(seconds: 2));
      expect(find.byType(IndicadorRecarga), findsNothing);
    });

    testWidgets('mientras recarga, la lista queda 72 más abajo', (
      tester,
    ) async {
      await abrir(tester);
      final antes = tester.getTopLeft(find.byType(TarjetaPublicacion).first).dy;
      await jalar(tester);
      for (
        var i = 0;
        i < 40 && modo(tester) != RefreshIndicatorMode.refresh;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(modo(tester), RefreshIndicatorMode.refresh);
      expect(
        tester.getTopLeft(find.byType(TarjetaPublicacion).first).dy,
        closeTo(antes + 72, 1),
      );
      await avanzar(tester, const Duration(seconds: 3));
    });

    testWidgets('si la recarga tarda más de 2 segundos, el círculo sigue hasta '
        'que termina', (tester) async {
      await abrir(tester);
      publicaciones.esperaInicio = Completer<void>();
      await jalar(tester);
      await avanzar(tester, const Duration(seconds: 5));
      expect(modo(tester), RefreshIndicatorMode.refresh);
      publicaciones.esperaInicio!.complete();
      await avanzar(tester, const Duration(seconds: 2));
      expect(modo(tester), isNot(RefreshIndicatorMode.refresh));
    });

    testWidgets('también limpia la pastilla', (tester) async {
      await abrir(tester);
      await llegaNueva(tester, 'n1');
      expect(aviso, findsOneWidget);
      await jalar(tester);
      await avanzar(tester, const Duration(seconds: 3));
      expect(aviso, findsNothing);
    });

    testWidgets('un jalón corto no recarga', (tester) async {
      await abrir(tester);
      await jalar(tester, 40);
      await tester.pump(const Duration(seconds: 3));
      expect(publicaciones.paginasInicio, [null]);
    });

    testWidgets('con la lista desplazada, deslizar hacia abajo solo sube la '
        'lista', (tester) async {
      await abrir(tester);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 150));
      await tester.pump(const Duration(seconds: 3));
      expect(publicaciones.paginasInicio, [null]);
    });
  });
}
