import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/paginas/publicar/publicar_page.dart';
import 'package:upsglam_movil/repositorios/publicaciones_repositorio.dart';

import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';
import 'package:upsglam_movil/servicios/datos_prueba_service.dart';

/// Registra lo que se publica en vez de copiar el archivo de la foto.
class PublicacionesFalsas extends PublicacionesRepositorio {
  PublicacionesFalsas() : super(DatosPruebaService());

  final publicadas = <String>[];

  @override
  Future<Publicacion> publicar({
    required String ruta,
    required Filtro filtro,
    required String texto,
  }) async {
    publicadas.add('$ruta|$texto');
    throw StateError('no se usa la publicación creada');
  }
}

void main() {
  late PublicacionesFalsas publicaciones;

  Future<void> abrir(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Provider<PublicacionesRepositorio>.value(
        value: publicaciones,
        child: const MaterialApp(
          home: PublicarPage(foto: Foto(ruta: '/tmp/foto.jpg')),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() => publicaciones = PublicacionesFalsas());

  testWidgets('Publicar pide confirmación antes de enviar', (tester) async {
    await abrir(tester);
    await tester.enterText(find.byType(TextFormField), '[prueba] hola');
    await tester.tap(find.text('Publicar'));
    await tester.pumpAndSettle();
    expect(find.byType(AppAlerta), findsOneWidget);
    expect(find.text('¿Publicar esta foto?'), findsOneWidget);
    expect(find.text('Cancelar'), findsOneWidget);
    expect(publicaciones.publicadas, isEmpty);
  });

  testWidgets('Cancelar no publica y conserva el texto escrito', (
    tester,
  ) async {
    await abrir(tester);
    await tester.enterText(find.byType(TextFormField), '[prueba] hola');
    await tester.tap(find.text('Publicar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.byType(AppAlerta), findsNothing);
    expect(publicaciones.publicadas, isEmpty);
    expect(find.text('[prueba] hola'), findsOneWidget);
  });

  testWidgets('Publicar en la alerta envía la foto con el texto', (
    tester,
  ) async {
    await abrir(tester);
    await tester.enterText(find.byType(TextFormField), '[prueba] hola');
    await tester.tap(find.text('Publicar'));
    await tester.pumpAndSettle();
    // El segundo "Publicar" es el botón de la alerta.
    await tester.tap(find.text('Publicar').last);
    await tester.pump();
    expect(publicaciones.publicadas, ['/tmp/foto.jpg|[prueba] hola']);
  });

  testWidgets('con un texto inválido no pide confirmación', (tester) async {
    await abrir(tester);
    await tester.enterText(find.byType(TextFormField), 'x' * 501);
    await tester.tap(find.text('Publicar'));
    await tester.pumpAndSettle();
    expect(find.byType(AppAlerta), findsNothing);
    expect(find.text('Máximo 500 caracteres'), findsOneWidget);
  });
}
