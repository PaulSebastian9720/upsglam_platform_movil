import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/componentes/app_icono.dart';
import 'package:upsglam_movil/componentes/imagen_app.dart';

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
}
