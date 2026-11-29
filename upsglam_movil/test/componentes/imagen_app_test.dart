import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/componentes/app_icono.dart';
import 'package:upsglam_movil/componentes/imagen_app.dart';
import 'package:upsglam_movil/tema/app_theme.dart';

/// PNG de un píxel.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

/// Un paquete de recursos cuya foto falla las primeras [fallos] veces que se
/// pide y después se carga, y que cuenta las veces que se pidió.
class _Paquete extends CachingAssetBundle {
  _Paquete(this.fallos);

  final int fallos;
  int pedidas = 0;

  @override
  Future<ByteData> load(String key) async {
    if (key != 'assets/foto.png') return rootBundle.load(key);
    pedidas++;
    if (pedidas <= fallos) throw FlutterError('no se pudo leer $key');
    return ByteData.sublistView(Uint8List.fromList(_png));
  }
}

void main() {
  Future<void> montar(WidgetTester tester, _Paquete paquete) async {
    await tester.pumpWidget(
      DefaultAssetBundle(
        bundle: paquete,
        child: const MaterialApp(
          home: SizedBox.square(
            dimension: 100,
            child: ImagenApp.recurso(
              'assets/foto.png',
              descripcion: 'Foto de prueba',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder alerta() =>
      find.byWidgetPredicate((w) => w is AppIcono && w.icono == Iconos.alerta);

  testWidgets('una foto que se carga no muestra la alerta', (tester) async {
    final paquete = _Paquete(0);
    await montar(tester, paquete);
    expect(alerta(), findsNothing);
    expect(paquete.pedidas, 1);
  });

  testWidgets('una foto que falla muestra la alerta y un toque la pide de '
      'nuevo', (tester) async {
    final paquete = _Paquete(1);
    await montar(tester, paquete);
    expect(paquete.pedidas, 1);
    expect(alerta(), findsOneWidget);
    await tester.tap(alerta());
    await tester.pumpAndSettle();
    expect(paquete.pedidas, 2);
    expect(alerta(), findsNothing);
  });

  testWidgets('si el reintento también falla, la alerta sigue y se puede '
      'volver a intentar', (tester) async {
    final paquete = _Paquete(2);
    await montar(tester, paquete);
    await tester.tap(alerta());
    await tester.pumpAndSettle();
    expect(paquete.pedidas, 2);
    expect(alerta(), findsOneWidget);
    await tester.tap(alerta());
    await tester.pumpAndSettle();
    expect(paquete.pedidas, 3);
    expect(alerta(), findsNothing);
  });

  testWidgets('la alerta se anuncia como un botón para reintentar', (
    tester,
  ) async {
    final semantica = tester.ensureSemantics();
    await montar(tester, _Paquete(1));
    expect(
      find.bySemanticsLabel('Reintentar cargar la foto: Foto de prueba'),
      findsOneWidget,
    );
    expect(
      tester.getSemantics(
        find.bySemanticsLabel('Reintentar cargar la foto: Foto de prueba'),
      ),
      matchesSemantics(
        label: 'Reintentar cargar la foto: Foto de prueba',
        isButton: true,
        hasTapAction: true,
      ),
    );
    semantica.dispose();
  });

  group('ajuste al marco', () {
    Future<void> montarEn(
      WidgetTester tester, {
      required ThemeData tema,
      bool recortar = false,
    }) async {
      await tester.pumpWidget(
        DefaultAssetBundle(
          bundle: _Paquete(0),
          child: MaterialApp(
            theme: tema,
            home: Align(
              child: SizedBox(
                width: 100,
                height: 200,
                child: ImagenApp.recurso(
                  'assets/foto.png',
                  descripcion: 'Foto de prueba',
                  recortar: recortar,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Image imagen(WidgetTester tester) =>
        tester.widget<Image>(find.byType(Image));

    Color fondoDelMarco(WidgetTester tester) => tester
        .widget<ColoredBox>(
          find
              .ancestor(
                of: find.byType(Image),
                matching: find.byType(ColoredBox),
              )
              .first,
        )
        .color;

    for (final paleta in [AppPaleta.oscura, AppPaleta.clara]) {
      testWidgets('una foto se ve completa y las bandas son del color de '
          'superficie del tema ${paleta.brillo.name}', (tester) async {
        final tema = paleta.brillo == Brightness.dark
            ? AppTheme.oscuro
            : AppTheme.claro;
        await montarEn(tester, tema: tema);
        expect(imagen(tester).fit, BoxFit.contain);
        expect(fondoDelMarco(tester), paleta.superficie);
        expect(paleta.superficie, isNot(paleta.fondo));
        // El marco conserva su tamaño: la foto no lo cambia ni se deforma.
        expect(tester.getSize(find.byType(Image)), const Size(100, 200));
      });
    }

    testWidgets('con recortar llena el marco y se recorta al centro', (
      tester,
    ) async {
      final tema = AppTheme.oscuro;
      await montarEn(tester, tema: tema, recortar: true);
      expect(imagen(tester).fit, BoxFit.cover);
      expect(fondoDelMarco(tester), tema.colorScheme.surfaceContainerHighest);
    });
  });
}
