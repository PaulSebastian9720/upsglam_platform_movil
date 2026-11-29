import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/componentes/boton_principal.dart';
import 'package:upsglam_movil/componentes/imagen_app.dart';
import 'package:upsglam_movil/componentes/rueda_filtro.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/fallo_guardado.dart';
import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/procesamiento.dart';
import 'package:upsglam_movil/paginas/editar/componentes/fila_niveles.dart';
import 'package:upsglam_movil/paginas/editar/editar_page.dart';
import 'package:upsglam_movil/paginas/historial_detalle/historial_detalle_page.dart';
import 'package:upsglam_movil/paginas/perfil/perfil_page.dart';
import 'package:upsglam_movil/repositorios/perfil_repositorio.dart';
import 'package:upsglam_movil/repositorios/procesamiento_repositorio.dart';
import 'package:upsglam_movil/repositorios/publicaciones_repositorio.dart';
import 'package:upsglam_movil/rutas/rutas.dart';
import 'package:upsglam_movil/tema/app_theme.dart';

import '../repositorios_falsos.dart';

const _ocupado = FalloApi(
  estado: 429,
  codigo: 'cola_llena',
  alerta: TipoAlerta.servidorOcupado,
);

void main() {
  late ProcesamientosFalsos procesamientos;

  Future<void> montar(WidgetTester tester, Widget app) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
  }

  setUp(() => procesamientos = ProcesamientosFalsos());

  group('Editar', () {
    late List<Object?> extras;
    late GoRouter router;

    /// Editar sobre la cámara, para ver a dónde lleva Publicar y Atrás.
    Future<void> abrir(WidgetTester tester) async {
      router = GoRouter(
        initialLocation: '/camara',
        routes: [
          GoRoute(
            path: '/camara',
            builder: (_, _) => const Scaffold(body: Text('cámara')),
          ),
          GoRoute(
            path: '/editar',
            builder: (_, _) => const EditarPage(foto: Foto(ruta: 'foto.webp')),
          ),
          GoRoute(
            path: Rutas.publicar,
            builder: (_, estado) {
              extras.add(estado.extra);
              return const Scaffold(body: Text('publicar'));
            },
          ),
          GoRoute(
            path: '/inicio',
            builder: (_, _) => const Scaffold(body: Text('inicio')),
          ),
        ],
      );
      await montar(
        tester,
        Provider<ProcesamientoRepositorio>.value(
          value: procesamientos,
          child: MaterialApp.router(
            theme: AppTheme.claro,
            routerConfig: router,
          ),
        ),
      );
      unawaited(router.push('/editar'));
      await tester.pumpAndSettle();
    }

    RuedaFiltro rueda(WidgetTester tester, Filtro filtro) => tester.widget(
      find.byWidgetPredicate((w) => w is RuedaFiltro && w.filtro == filtro),
    );

    /// Toca la rueda de un filtro con niveles y luego una miniatura de su fila.
    Future<void> aplicarNivel(
      WidgetTester tester,
      String filtro,
      String nivel,
    ) async {
      await tester.tap(find.text(filtro));
      await tester.pumpAndSettle();
      await tester.tap(find.text(nivel));
      await tester.pumpAndSettle();
    }

    setUp(() => extras = []);

    for (final (tema, nombre, iconos) in [
      (AppTheme.oscuro, 'oscuro', SystemUiOverlayStyle.light),
      (AppTheme.claro, 'claro', SystemUiOverlayStyle.dark),
    ]) {
      testWidgets('con el tema $nombre, los iconos de la barra del teléfono '
          'contrastan con el fondo y la foto empieza bajo la barra', (
        tester,
      ) async {
        tester.view.padding = const FakeViewPadding(top: 40);
        addTearDown(tester.view.resetPadding);
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) =>
                  const EditarPage(foto: Foto(ruta: 'foto.webp')),
            ),
          ],
        );
        await montar(
          tester,
          Provider<ProcesamientoRepositorio>.value(
            value: procesamientos,
            child: MaterialApp.router(theme: tema, routerConfig: router),
          ),
        );
        final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
        );
        expect(region.value, iconos);
        // Bajo la barra queda el fondo del tema, no la foto.
        expect(
          tester.getTopLeft(find.byType(ImagenApp)).dy,
          greaterThanOrEqualTo(40),
        );
      });
    }

    testWidgets('tocar un filtro lo pide al servidor y deja marcada su rueda', (
      tester,
    ) async {
      await abrir(tester);
      expect(rueda(tester, Filtro.original).seleccionada, isTrue);
      await tester.tap(find.text('UPS'));
      await tester.pumpAndSettle();
      expect(procesamientos.aplicados, [
        (ruta: 'foto.webp', filtro: Filtro.ups),
      ]);
      expect(rueda(tester, Filtro.ups).seleccionada, isTrue);
      expect(rueda(tester, Filtro.ups).cargando, isFalse);
      expect(find.byType(AppAlerta), findsNothing);
    });

    testWidgets(
      'mientras espera gira la rueda, Publicar queda inactivo y un doble '
      'toque envía una sola solicitud',
      (tester) async {
        procesamientos.espera = Completer<void>();
        await abrir(tester);
        await tester.tap(find.text('UPS'));
        await tester.pump();
        await tester.tap(find.text('UPS'));
        await tester.pump();
        expect(rueda(tester, Filtro.ups).cargando, isTrue);
        expect(
          find.descendant(
            of: find.byWidgetPredicate(
              (w) => w is RuedaFiltro && w.filtro == Filtro.ups,
            ),
            matching: find.byType(CircularProgressIndicator),
          ),
          findsOneWidget,
        );
        expect(
          tester.widget<BotonPrincipal>(find.byType(BotonPrincipal)).alPulsar,
          isNull,
        );
        // Otro filtro tampoco se envía hasta que termine el primero.
        await tester.tap(find.text('Nitidez'));
        await tester.pump();
        expect(procesamientos.aplicados, hasLength(1));
        procesamientos.espera!.complete();
        await tester.pumpAndSettle();
        expect(procesamientos.aplicados, hasLength(1));
        expect(rueda(tester, Filtro.ups).cargando, isFalse);
        expect(
          tester.widget<BotonPrincipal>(find.byType(BotonPrincipal)).alPulsar,
          isNotNull,
        );
      },
    );

    testWidgets('Publicar lleva el resultado y el id de su procesamiento', (
      tester,
    ) async {
      await abrir(tester);
      await aplicarNivel(tester, 'Nitidez', 'Medio');
      await tester.tap(find.text('Publicar'));
      await tester.pumpAndSettle();
      final foto = extras.single as Foto;
      expect(foto.ruta, 'http://servidor/r/n1.jpg?firma=1');
      expect(foto.filtro, Filtro.nitidez);
      expect(foto.procesamientoId, 'n1');
    });

    testWidgets('Media, UPS y Media envía dos solicitudes y la tercera muestra '
        'lo guardado, también tras pasar por Publicar', (tester) async {
      await abrir(tester);
      await aplicarNivel(tester, 'Media', 'Medio');
      await tester.tap(find.text('UPS'));
      await tester.pumpAndSettle();
      // Se pasa a Publicar y se vuelve a Editar para cambiar de filtro.
      await tester.tap(find.text('Publicar'));
      await tester.pumpAndSettle();
      expect(find.text('publicar'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(EditarPage), findsOneWidget);
      expect(rueda(tester, Filtro.ups).seleccionada, isTrue);
      await aplicarNivel(tester, 'Media', 'Medio');
      expect(procesamientos.peticiones, [
        (ruta: 'foto.webp', originalDe: null, filtro: Filtro.media),
        (ruta: null, originalDe: 'n1', filtro: Filtro.ups),
      ]);
      expect(rueda(tester, Filtro.media).seleccionada, isTrue);
      expect(rueda(tester, Filtro.media).cargando, isFalse);
      // Publicar lleva el procesamiento del filtro que quedó elegido.
      await tester.tap(find.text('Publicar'));
      await tester.pumpAndSettle();
      expect((extras.last as Foto).procesamientoId, 'n1');
      expect((extras.last as Foto).filtro, Filtro.media);
    });

    testWidgets('al publicar, otra foto empieza sin filtros guardados', (
      tester,
    ) async {
      await abrir(tester);
      await aplicarNivel(tester, 'Media', 'Medio');
      await tester.tap(find.text('Publicar'));
      await tester.pumpAndSettle();
      // Publicar cierra todo el flujo y lleva a Inicio.
      router.go('/inicio');
      await tester.pumpAndSettle();
      expect(find.byType(EditarPage), findsNothing);
      // La siguiente foto parte de cero: sube la imagen, no envía un origen.
      unawaited(router.push('/editar'));
      await tester.pumpAndSettle();
      await aplicarNivel(tester, 'Media', 'Medio');
      expect(procesamientos.peticiones, [
        (ruta: 'foto.webp', originalDe: null, filtro: Filtro.media),
        (ruta: 'foto.webp', originalDe: null, filtro: Filtro.media),
      ]);
    });

    testWidgets('salir de Editar descarta los filtros guardados', (
      tester,
    ) async {
      await abrir(tester);
      await aplicarNivel(tester, 'Media', 'Medio');
      await tester.tap(find.byTooltip('Volver a la cámara'));
      await tester.pumpAndSettle();
      expect(find.text('cámara'), findsOneWidget);
      unawaited(router.push('/editar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('UPS'));
      await tester.pumpAndSettle();
      expect(procesamientos.peticiones.last, (
        ruta: 'foto.webp',
        originalDe: null,
        filtro: Filtro.ups,
      ));
    });

    testWidgets('un 409 en curso avisa sin romper la pantalla', (tester) async {
      await abrir(tester);
      await aplicarNivel(tester, 'Media', 'Medio');
      procesamientos
        ..fallo = const FalloApi(estado: 409, codigo: 'procesamiento_en_curso')
        ..fallosPendientes = 1;
      await tester.tap(find.text('UPS'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Este filtro ya se está aplicando. Inténtalo en unos segundos',
        ),
        findsOneWidget,
      );
      expect(find.byType(AppAlerta), findsNothing);
      expect(rueda(tester, Filtro.ups).cargando, isFalse);
      expect(rueda(tester, Filtro.media).seleccionada, isTrue);
      expect(
        tester.widget<BotonPrincipal>(find.byType(BotonPrincipal)).alPulsar,
        isNotNull,
      );
    });

    group('niveles', () {
      FilaNiveles fila(WidgetTester tester) =>
          tester.widget(find.byType(FilaNiveles));

      List<Image> miniaturas(WidgetTester tester) => [
        for (final e in tester.widgetList<Image>(
          find.descendant(
            of: find.byType(FilaNiveles),
            matching: find.byType(Image),
          ),
        ))
          e,
      ];

      /// Toca un texto, desplazando antes lo que lo contiene si hace falta.
      Future<void> tocar(WidgetTester tester, String texto) async {
        await tester.ensureVisible(find.text(texto));
        await tester.pump();
        await tester.tap(find.text(texto));
      }

      double opacidad(WidgetTester tester, String texto) => tester
          .widget<Opacity>(
            find
                .ancestor(of: find.text(texto), matching: find.byType(Opacity))
                .first,
          )
          .opacity;

      testWidgets('tocar una rueda con niveles muestra su fila sin ningún '
          'nivel marcado y sin llamar al servidor', (tester) async {
        await abrir(tester);
        expect(find.byType(FilaNiveles), findsNothing);
        for (final (filtro, niveles) in [
          ('Nitidez', ['Mínimo', 'Bajo', 'Medio', 'Fuerte', 'Máximo']),
          ('Laplaciano', ['Mínimo', 'Bajo', 'Medio', 'Fuerte', 'Máximo']),
          ('Relieve', ['Mínimo', 'Bajo', 'Medio', 'Fuerte', 'Máximo']),
          ('Media', ['Bajo', 'Medio', 'Fuerte']),
          ('Sobel', ['Horizontal', 'Vertical', 'Ambas']),
        ]) {
          await tocar(tester, filtro);
          await tester.pumpAndSettle();
          expect(fila(tester).niveles.map((n) => n.nombre), niveles);
          expect(fila(tester).marcado, isNull);
          expect(fila(tester).aplicando, isNull);
          for (final nivel in niveles) {
            expect(find.text(nivel), findsOneWidget);
          }
        }
        expect(procesamientos.peticiones, isEmpty);
        expect(find.byType(AppAlerta), findsNothing);
        // La foto sigue siendo la original y no se puede publicar todavía.
        expect(
          tester.widget<ImagenApp>(find.byType(ImagenApp)).descripcion,
          'Tu foto',
        );
      });

      testWidgets('UPS y Original no tienen niveles: no hay fila y tocar UPS '
          'aplica', (tester) async {
        await abrir(tester);
        await tocar(tester, 'Nitidez');
        await tester.pumpAndSettle();
        expect(find.byType(FilaNiveles), findsOneWidget);
        await tocar(tester, 'UPS');
        await tester.pumpAndSettle();
        expect(find.byType(FilaNiveles), findsNothing);
        expect(procesamientos.aplicados, [
          (ruta: 'foto.webp', filtro: Filtro.ups),
        ]);
        expect(procesamientos.niveles, [null]);
        await tocar(tester, 'Laplaciano');
        await tester.pumpAndSettle();
        await tocar(tester, 'Original');
        await tester.pumpAndSettle();
        expect(find.byType(FilaNiveles), findsNothing);
      });

      testWidgets('las miniaturas son rectas: 106x72 con tres niveles y 100x68 '
          'con cinco', (tester) async {
        await abrir(tester);
        await tocar(tester, 'Media');
        await tester.pumpAndSettle();
        expect(miniaturas(tester), hasLength(3));
        for (final imagen
            in find
                .descendant(
                  of: find.byType(FilaNiveles),
                  matching: find.byType(Image),
                )
                .evaluate()) {
          expect(
            tester.getSize(find.byWidget(imagen.widget)),
            const Size(106, 72),
          );
        }
        await tocar(tester, 'Nitidez');
        await tester.pumpAndSettle();
        expect(miniaturas(tester), hasLength(5));
        for (final imagen
            in find
                .descendant(
                  of: find.byType(FilaNiveles),
                  matching: find.byType(Image),
                )
                .evaluate()) {
          expect(
            tester.getSize(find.byWidget(imagen.widget)),
            const Size(100, 68),
          );
        }
        // No hay esquinas redondeadas en las miniaturas.
        expect(
          find.descendant(
            of: find.byType(FilaNiveles),
            matching: find.byType(ClipRRect),
          ),
          findsNothing,
        );
      });

      testWidgets('tocar una miniatura envía su valor, la marca y activa '
          'Publicar', (tester) async {
        await abrir(tester);
        await tocar(tester, 'Laplaciano');
        await tester.pumpAndSettle();
        expect(
          tester.widget<BotonPrincipal>(find.byType(BotonPrincipal)).alPulsar,
          isNull,
        );
        await tocar(tester, 'Fuerte');
        await tester.pumpAndSettle();
        expect(
          tester.widget<BotonPrincipal>(find.byType(BotonPrincipal)).alPulsar,
          isNotNull,
        );
        expect(procesamientos.peticiones, [
          (ruta: 'foto.webp', originalDe: null, filtro: Filtro.laplaciano),
        ]);
        expect(procesamientos.niveles, ['8']);
        expect(fila(tester).marcado?.nombre, 'Fuerte');
        expect(rueda(tester, Filtro.laplaciano).seleccionada, isTrue);
        expect(find.byType(AppAlerta), findsNothing);
      });

      testWidgets('mientras aplica gira la rueda, la miniatura tocada queda '
          'marcada, lo demás se atenúa y bloquea y Publicar queda inactivo', (
        tester,
      ) async {
        await abrir(tester);
        await tocar(tester, 'Laplaciano');
        await tester.pumpAndSettle();
        procesamientos.espera = Completer<void>();
        await tocar(tester, 'Bajo');
        await tester.pump();
        expect(rueda(tester, Filtro.laplaciano).cargando, isTrue);
        expect(rueda(tester, Filtro.laplaciano).bloqueada, isFalse);
        expect(fila(tester).aplicando?.nombre, 'Bajo');
        expect(fila(tester).marcado?.nombre, 'Bajo');
        expect(opacidad(tester, 'Bajo'), 1);
        expect(opacidad(tester, 'Fuerte'), AppMedida.opacidadBloqueada);
        for (final filtro in Filtro.values.where(
          (f) => f != Filtro.laplaciano,
        )) {
          expect(rueda(tester, filtro).bloqueada, isTrue, reason: filtro.name);
        }
        expect(
          tester.widget<BotonPrincipal>(find.byType(BotonPrincipal)).alPulsar,
          isNull,
        );
        // Ni otra miniatura ni otras ruedas envían nada.
        await tocar(tester, 'Fuerte');
        await tocar(tester, 'Media');
        await tocar(tester, 'UPS');
        await tester.pump();
        expect(procesamientos.peticiones, hasLength(1));
        expect(find.text('Media'), findsOneWidget);
        procesamientos.espera!.complete();
        await tester.pumpAndSettle();
        expect(rueda(tester, Filtro.laplaciano).cargando, isFalse);
        expect(fila(tester).aplicando, isNull);
        expect(opacidad(tester, 'Fuerte'), 1);
        expect(rueda(tester, Filtro.ups).bloqueada, isFalse);
        expect(
          tester.widget<BotonPrincipal>(find.byType(BotonPrincipal)).alPulsar,
          isNotNull,
        );
      });

      testWidgets('volver a un nivel ya aplicado no envía solicitudes y deja '
          'una fila por variante distinta', (tester) async {
        await abrir(tester);
        await tocar(tester, 'Laplaciano');
        await tester.pumpAndSettle();
        await tocar(tester, 'Bajo');
        await tester.pumpAndSettle();
        await tocar(tester, 'Fuerte');
        await tester.pumpAndSettle();
        await tocar(tester, 'Sobel');
        await tester.pumpAndSettle();
        await tocar(tester, 'Horizontal');
        await tester.pumpAndSettle();
        // Se vuelve a Laplaciano: la fila se abre sin nivel marcado.
        await tocar(tester, 'Laplaciano');
        await tester.pumpAndSettle();
        expect(fila(tester).marcado, isNull);
        await tocar(tester, 'Bajo');
        await tester.pumpAndSettle();
        expect(fila(tester).marcado?.nombre, 'Bajo');
        expect(procesamientos.niveles, ['4', '8', 'horizontal']);
        expect(procesamientos.peticiones, hasLength(3));
        expect(
          tester.widget<BotonPrincipal>(find.byType(BotonPrincipal)).alPulsar,
          isNotNull,
        );
        // Publicar lleva el procesamiento de Laplaciano Bajo, el primero.
        await tocar(tester, 'Publicar');
        await tester.pumpAndSettle();
        final foto = extras.single as Foto;
        expect(foto.procesamientoId, 'n1');
        expect(foto.filtro, Filtro.laplaciano);
      });

      testWidgets('con la fila de cinco cabe en 360x640 con letra al 130 %', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await abrir(tester);
        tester.view.physicalSize = const Size(360, 640);
        await tester.pumpAndSettle();
        await tocar(tester, 'Nitidez');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(FilaNiveles), findsOneWidget);
        // La foto conserva espacio y Publicar sigue a la vista.
        expect(tester.getSize(find.byType(ImagenApp)).height, greaterThan(150));
        expect(tester.getBottomRight(find.text('Publicar')).dy, lessThan(640));
      });

      testWidgets('la fila de cinco se desliza y se detiene en una miniatura: '
          'se ven tres y asoma la cuarta', (tester) async {
        await abrir(tester);
        await tester.tap(find.text('Nitidez'));
        await tester.pumpAndSettle();
        final izquierdas = [
          for (final nombre in ['Mínimo', 'Bajo', 'Medio', 'Fuerte', 'Máximo'])
            tester.getTopLeft(find.text(nombre)).dx,
        ];
        expect(izquierdas[2], lessThan(390));
        expect(izquierdas[3], lessThan(390));
        expect(izquierdas[4], greaterThan(390));
        final posicion = tester
            .state<ScrollableState>(
              find.descendant(
                of: find.byType(FilaNiveles),
                matching: find.byType(Scrollable),
              ),
            )
            .position;
        await tester.drag(find.byType(FilaNiveles), const Offset(-150, 0));
        await tester.pumpAndSettle();
        expect(posicion.pixels, 112);
        // Deslizar no aplica nada.
        expect(procesamientos.peticiones, isEmpty);
      });
    });

    BotonPrincipal publicar(WidgetTester tester) =>
        tester.widget(find.byType(BotonPrincipal));

    testWidgets('Publicar está inactivo sin filtro aplicado y se activa con un '
        'nivel aplicado', (tester) async {
      await abrir(tester);
      expect(publicar(tester).alPulsar, isNull);
      await tester.tap(find.text('Publicar'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(extras, isEmpty);
      expect(find.text('publicar'), findsNothing);
      // Abrir la fila de niveles tampoco lo activa.
      await tester.tap(find.text('Nitidez'));
      await tester.pumpAndSettle();
      expect(publicar(tester).alPulsar, isNull);
      await tester.tap(find.text('Medio'));
      await tester.pumpAndSettle();
      expect(publicar(tester).alPulsar, isNotNull);
      await tester.tap(find.text('Publicar'));
      await tester.pumpAndSettle();
      expect((extras.single as Foto).procesamientoId, 'n1');
    });

    testWidgets('al volver a Original, Publicar queda inactivo', (
      tester,
    ) async {
      await abrir(tester);
      await aplicarNivel(tester, 'Nitidez', 'Medio');
      expect(publicar(tester).alPulsar, isNotNull);
      await tester.tap(find.text('Original'));
      await tester.pumpAndSettle();
      expect(publicar(tester).alPulsar, isNull);
      expect(extras, isEmpty);
    });

    for (final (fallo, mensaje) in [
      (_ocupado, 'Hay mucha gente aplicando filtros'),
      (
        const FalloApi(
          estado: 503,
          codigo: 'gpu_no_disponible',
          alerta: TipoAlerta.filtrosNoDisponibles,
        ),
        'Los filtros no están disponibles',
      ),
      (const FalloApi(alerta: TipoAlerta.sinConexion), 'No hay conexión'),
    ]) {
      testWidgets('"$mensaje": Reintentar repite la misma foto y filtro', (
        tester,
      ) async {
        procesamientos
          ..fallo = fallo
          ..fallosPendientes = 1;
        await abrir(tester);
        await aplicarNivel(tester, 'Media', 'Medio');
        expect(find.text(mensaje), findsOneWidget);
        // La rueda no queda en espera, su fila sigue abierta sin ningún nivel
        // marcado y la foto es la de antes.
        expect(rueda(tester, Filtro.media).cargando, isFalse);
        expect(rueda(tester, Filtro.media).seleccionada, isTrue);
        expect(find.byType(FilaNiveles), findsOneWidget);
        expect(find.byType(ImagenApp), findsOneWidget);
        await tester.tap(find.text('Reintentar'));
        await tester.pumpAndSettle();
        expect(procesamientos.aplicados, [
          (ruta: 'foto.webp', filtro: Filtro.media),
          (ruta: 'foto.webp', filtro: Filtro.media),
        ]);
        expect(procesamientos.niveles, ['medio', 'medio']);
        expect(find.byType(AppAlerta), findsNothing);
        expect(rueda(tester, Filtro.media).seleccionada, isTrue);
      });
    }

    testWidgets('Cancelar no vuelve a enviar y conserva la foto', (
      tester,
    ) async {
      procesamientos.fallo = _ocupado;
      await abrir(tester);
      await aplicarNivel(tester, 'Nitidez', 'Medio');
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(procesamientos.aplicados, hasLength(1));
      expect(find.byType(AppAlerta), findsNothing);
      expect(find.byType(EditarPage), findsOneWidget);
    });

    for (final (estado, alerta, mensaje) in [
      (
        415,
        TipoAlerta.archivoNoValido,
        'Ese archivo no es una foto JPG, PNG o WEBP',
      ),
      (413, TipoAlerta.fotoMuyGrande, 'La foto es muy grande'),
    ]) {
      testWidgets('$estado pide elegir otra y vuelve a la cámara', (
        tester,
      ) async {
        procesamientos.fallo = FalloApi(estado: estado, alerta: alerta);
        await abrir(tester);
        await aplicarNivel(tester, 'Nitidez', 'Medio');
        expect(find.text(mensaje), findsOneWidget);
        await tester.tap(find.text('Elegir otra'));
        await tester.pumpAndSettle();
        expect(find.text('cámara'), findsOneWidget);
        expect(procesamientos.aplicados, hasLength(1));
      });
    }

    testWidgets('un error sin alerta definida se avisa con un mensaje breve', (
      tester,
    ) async {
      procesamientos.fallo = const FalloApi(
        estado: 502,
        codigo: 'error_procesamiento',
      );
      await abrir(tester);
      await tester.tap(find.text('UPS'));
      await tester.pumpAndSettle();
      expect(find.byType(AppAlerta), findsNothing);
      expect(find.text('No se pudo aplicar el filtro'), findsOneWidget);
      expect(rueda(tester, Filtro.original).seleccionada, isTrue);
    });
  });

  group('Historial', () {
    final fechas = DateTime(2026, 11, 28, 12);

    List<Procesamiento> historial(int cuantos) => [
      for (var i = 0; i < cuantos; i++)
        procesamientoLista(
          'h$i',
          creado: fechas.subtract(Duration(minutes: i)),
        ),
    ];

    GoRouter router(Widget inicio) => GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => inicio),
        GoRoute(
          path: '/perfil/historial/:id',
          builder: (_, estado) =>
              HistorialDetallePage(id: estado.pathParameters['id']!),
        ),
        GoRoute(
          path: Rutas.publicar,
          builder: (context, estado) => Scaffold(
            body: Column(
              children: [
                Text('publicar ${(estado.extra! as Foto).procesamientoId}'),
                TextButton(
                  onPressed: context.pop,
                  child: const Text('Cerrar publicar'),
                ),
              ],
            ),
          ),
        ),
        GoRoute(
          path: '/publicacion/:id',
          builder: (_, estado) => Scaffold(
            body: Text('publicación ${estado.pathParameters['id']}'),
          ),
        ),
      ],
    );

    Future<void> abrir(WidgetTester tester, Widget inicio) => montar(
      tester,
      MultiProvider(
        providers: [
          Provider<PerfilRepositorio>.value(value: PerfilesFalsos()),
          Provider<PublicacionesRepositorio>.value(
            value: PublicacionesFalsas(),
          ),
          Provider<ProcesamientoRepositorio>.value(value: procesamientos),
        ],
        child: MaterialApp.router(
          theme: AppTheme.claro,
          routerConfig: router(inicio),
        ),
      ),
    );

    Future<void> abrirHistorial(WidgetTester tester) async {
      await abrir(tester, const PerfilPage());
      await tester.tap(find.text('Historial'));
      await tester.pumpAndSettle();
    }

    testWidgets('pide la primera página sin cursor y muestra el estado', (
      tester,
    ) async {
      procesamientos.historialLista.addAll([
        procesamientoLista('a'),
        procesamientoFallo('b', filtro: Filtro.sobel),
      ]);
      await abrirHistorial(tester);
      expect(procesamientos.paginas, [null]);
      expect(find.text('UPS'), findsOneWidget);
      expect(find.text('Lista'), findsOneWidget);
      expect(find.text('Sobel'), findsOneWidget);
      expect(find.text('Falló'), findsOneWidget);
    });

    testWidgets('pide la siguiente página con el cursor al llegar al final', (
      tester,
    ) async {
      procesamientos.historialLista.addAll(historial(20));
      await abrirHistorial(tester);
      expect(procesamientos.paginas, [null]);
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(procesamientos.paginas, [null, '15']);
    });

    testWidgets('un historial vacío lo dice', (tester) async {
      await abrirHistorial(tester);
      expect(
        find.text('Aquí verás las fotos a las que les pongas un filtro'),
        findsOneWidget,
      );
    });

    testWidgets('si falla, ofrece reintentar', (tester) async {
      procesamientos.fallo = const FalloApi(estado: 500);
      await abrirHistorial(tester);
      expect(find.text('No se pudo cargar tu historial'), findsOneWidget);
      procesamientos.fallo = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('No se pudo cargar tu historial'), findsNothing);
    });

    testWidgets('un filtro nuevo vuelve a pedir el historial abierto', (
      tester,
    ) async {
      procesamientos.historialLista.add(procesamientoLista('a'));
      await abrirHistorial(tester);
      await procesamientos.aplicar(ruta: 'x', filtro: Filtro.sobel);
      await tester.pumpAndSettle();
      expect(procesamientos.paginas, [null, null]);
      expect(find.text('Sobel'), findsOneWidget);
    });

    testWidgets('tocar una fila abre el detalle', (tester) async {
      procesamientos.historialLista.add(procesamientoLista('a'));
      await abrirHistorial(tester);
      await tester.tap(find.text('UPS'));
      await tester.pumpAndSettle();
      expect(find.byType(HistorialDetallePage), findsOneWidget);
      expect(find.text('Guardar'), findsOneWidget);
    });

    group('detalle', () {
      Future<void> detalle(WidgetTester tester, Procesamiento p) async {
        procesamientos.historialLista.add(p);
        await abrir(tester, HistorialDetallePage(id: p.id));
      }

      testWidgets('Guardar guarda el resultado una sola vez y lo avisa', (
        tester,
      ) async {
        await detalle(tester, procesamientoLista('a'));
        procesamientos.espera = Completer<void>();
        await tester.tap(find.text('Guardar'));
        await tester.pump();
        await tester.tap(find.text('Guardar'));
        await tester.pump();
        expect(procesamientos.guardados, ['a']);
        procesamientos.espera!.complete();
        await tester.pumpAndSettle();
        expect(find.text('Foto guardada en tu galería'), findsOneWidget);
        expect(procesamientos.guardados, ['a']);
      });

      testWidgets('sin publicación ofrece Publicar y no el acceso a ella', (
        tester,
      ) async {
        await detalle(tester, procesamientoLista('a'));
        expect(find.text('Publicar'), findsOneWidget);
        expect(find.text('Ver publicación'), findsNothing);
        await tester.tap(find.text('Publicar'));
        await tester.pumpAndSettle();
        expect(find.text('publicar a'), findsOneWidget);
      });

      testWidgets('con publicación no ofrece Publicar y abre la publicación', (
        tester,
      ) async {
        await detalle(tester, procesamientoLista('a', publicacionId: 'pub-1'));
        expect(find.text('Publicar'), findsNothing);
        expect(find.text('Guardar'), findsOneWidget);
        await tester.tap(find.text('Ver publicación'));
        await tester.pumpAndSettle();
        expect(find.text('publicación pub-1'), findsOneWidget);
      });

      testWidgets(
        'al volver de Publicar ya publicada deja de ofrecer Publicar',
        (tester) async {
          await detalle(tester, procesamientoLista('a'));
          await tester.tap(find.text('Publicar'));
          await tester.pumpAndSettle();
          // La publicación se crea mientras Publicar está abierta.
          procesamientos.historialLista[0] = procesamientoLista(
            'a',
            publicacionId: 'pub-1',
          );
          await tester.tap(find.text('Cerrar publicar'));
          await tester.pumpAndSettle();
          expect(find.text('Publicar'), findsNothing);
          expect(find.text('Ver publicación'), findsOneWidget);
        },
      );

      testWidgets('un filtro fallido no ofrece Publicar ni Ver publicación', (
        tester,
      ) async {
        await detalle(tester, procesamientoFallo('f'));
        expect(find.text('Publicar'), findsNothing);
        expect(find.text('Ver publicación'), findsNothing);
      });

      testWidgets('sin acceso a la galería lo explica', (tester) async {
        await detalle(tester, procesamientoLista('a'));
        procesamientos.falloGuardado = const FalloGuardado(sinPermiso: true);
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        expect(
          find.text('Permite el acceso a la galería para guardar la foto'),
          findsOneWidget,
        );
      });

      testWidgets('sin conexión ofrece repetir el guardado', (tester) async {
        await detalle(tester, procesamientoLista('a'));
        procesamientos.falloGuardado = const FalloApi(
          alerta: TipoAlerta.sinConexion,
        );
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        expect(find.text('No hay conexión'), findsOneWidget);
        procesamientos.falloGuardado = null;
        await tester.tap(find.text('Reintentar'));
        await tester.pumpAndSettle();
        expect(procesamientos.guardados, ['a', 'a']);
        expect(find.text('Foto guardada en tu galería'), findsOneWidget);
      });

      testWidgets('otro error de guardado se avisa con un mensaje breve', (
        tester,
      ) async {
        await detalle(tester, procesamientoLista('a'));
        procesamientos.falloGuardado = const FalloGuardado();
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        expect(find.text('No se pudo guardar la foto'), findsOneWidget);
      });

      testWidgets('Publicar lleva el resultado y su procesamiento', (
        tester,
      ) async {
        await detalle(tester, procesamientoLista('a'));
        await tester.tap(find.text('Publicar'));
        await tester.pumpAndSettle();
        expect(find.text('publicar a'), findsOneWidget);
      });

      testWidgets('un filtro que falló se pide de nuevo con Reintentar', (
        tester,
      ) async {
        await detalle(tester, procesamientoFallo('f', filtro: Filtro.media));
        expect(
          find.text('No se pudo aplicar. Tu foto sigue aquí.'),
          findsOneWidget,
        );
        await tester.tap(find.text('Reintentar'));
        await tester.pumpAndSettle();
        expect(procesamientos.reintentados, ['f']);
        expect(procesamientos.aplicados.single.filtro, Filtro.media);
        // Ahora muestra el procesamiento nuevo, ya listo.
        expect(find.text('Guardar'), findsOneWidget);
        expect(find.text('Lista'), findsOneWidget);
      });

      testWidgets('si el servidor sigue ocupado muestra su alerta', (
        tester,
      ) async {
        await detalle(tester, procesamientoFallo('f'));
        procesamientos.fallo = _ocupado;
        await tester.tap(find.text('Reintentar'));
        await tester.pumpAndSettle();
        expect(find.text('Hay mucha gente aplicando filtros'), findsOneWidget);
        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
        expect(find.text('Reintentar'), findsOneWidget);
        expect(procesamientos.reintentados, ['f']);
      });

      testWidgets('sin el original en el servidor no se ofrece Reintentar', (
        tester,
      ) async {
        await detalle(
          tester,
          Procesamiento(
            id: 'f',
            filtro: Filtro.media,
            estado: EstadoProcesamiento.fallo,
            creado: fechas,
            error: 'storage_no_disponible',
          ),
        );
        expect(find.text('Reintentar'), findsNothing);
      });

      testWidgets('un procesamiento que no existe se puede reintentar leer', (
        tester,
      ) async {
        await abrir(tester, const HistorialDetallePage(id: 'no-existe'));
        expect(find.text('No se pudo abrir este filtro'), findsOneWidget);
        expect(find.text('Reintentar'), findsOneWidget);
      });
    });
  });
}
