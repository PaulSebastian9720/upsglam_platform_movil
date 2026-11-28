import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/paginas/publicar/publicar_page.dart';
import 'package:upsglam_movil/repositorios/publicaciones_repositorio.dart';
import 'package:upsglam_movil/rutas/rutas.dart';

import '../repositorios_falsos.dart';

void main() {
  late PublicacionesFalsas publicaciones;

  Future<void> abrir(
    WidgetTester tester, {
    Foto foto = const Foto(
      ruta: 'http://servidor/r/n1.jpg',
      filtro: Filtro.ups,
      procesamientoId: 'n1',
    ),
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Provider<PublicacionesRepositorio>.value(
        value: publicaciones,
        child: MaterialApp.router(
          routerConfig: GoRouter(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => PublicarPage(foto: foto),
              ),
              GoRoute(
                path: Rutas.inicio,
                builder: (_, _) => const Scaffold(body: Text('Inicio')),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> publicar(
    WidgetTester tester, {
    String texto = '[prueba] hola',
  }) async {
    await tester.enterText(find.byType(TextFormField), texto);
    await tester.tap(find.text('Publicar'));
    await tester.pumpAndSettle();
  }

  setUp(() => publicaciones = PublicacionesFalsas());

  testWidgets('Publicar pide confirmación antes de enviar', (tester) async {
    await abrir(tester);
    await publicar(tester);
    expect(find.byType(AppAlerta), findsOneWidget);
    expect(find.text('¿Publicar esta foto?'), findsOneWidget);
    expect(find.text('Cancelar'), findsOneWidget);
    expect(publicaciones.publicadas, isEmpty);
  });

  testWidgets('Cancelar no publica y conserva el texto escrito', (
    tester,
  ) async {
    await abrir(tester);
    await publicar(tester);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.byType(AppAlerta), findsNothing);
    expect(publicaciones.publicadas, isEmpty);
    expect(find.text('[prueba] hola'), findsOneWidget);
  });

  testWidgets('Publicar en la alerta envía el procesamiento, el texto y '
      'privada, y lleva a Inicio', (tester) async {
    await abrir(tester);
    await publicar(tester);
    // El segundo "Publicar" es el botón de la alerta.
    await tester.tap(find.text('Publicar').last);
    await tester.pumpAndSettle();
    expect(publicaciones.publicadas, [
      (procesamientoId: 'n1', texto: '[prueba] hola', privada: false),
    ]);
    expect(find.text('Inicio'), findsOneWidget);
  });

  testWidgets('con un texto inválido no pide confirmación', (tester) async {
    await abrir(tester);
    await publicar(tester, texto: 'x' * 501);
    expect(find.byType(AppAlerta), findsNothing);
    expect(find.text('Máximo 500 caracteres'), findsOneWidget);
    expect(publicaciones.publicadas, isEmpty);
  });

  testWidgets('sin conexión ofrece reintentar con el mismo texto', (
    tester,
  ) async {
    publicaciones.falloEscritura = const FalloApi(
      alerta: TipoAlerta.sinConexion,
    );
    await abrir(tester);
    await publicar(tester);
    await tester.tap(find.text('Publicar').last);
    await tester.pumpAndSettle();
    expect(find.text('No hay conexión'), findsOneWidget);
    publicaciones.falloEscritura = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(publicaciones.publicadas, hasLength(2));
    expect(publicaciones.publicadas.last.texto, '[prueba] hola');
    expect(find.text('Inicio'), findsOneWidget);
  });

  testWidgets('una foto ya publicada se avisa y no sale de la pantalla', (
    tester,
  ) async {
    publicaciones.falloEscritura = const FalloApi(
      estado: 409,
      codigo: 'ya_publicado',
    );
    await abrir(tester);
    await publicar(tester);
    await tester.tap(find.text('Publicar').last);
    await tester.pumpAndSettle();
    expect(find.text('Esta foto ya está publicada'), findsOneWidget);
    expect(find.text('Inicio'), findsNothing);
  });

  testWidgets('otro error avisa que no se pudo publicar', (tester) async {
    publicaciones.falloEscritura = const FalloApi(estado: 500);
    await abrir(tester);
    await publicar(tester);
    await tester.tap(find.text('Publicar').last);
    await tester.pumpAndSettle();
    expect(find.text('No se pudo publicar'), findsOneWidget);
  });

  testWidgets('una foto sin procesamiento no se envía al servidor', (
    tester,
  ) async {
    await abrir(tester, foto: const Foto(ruta: '/tmp/foto.jpg'));
    await publicar(tester);
    await tester.tap(find.text('Publicar').last);
    await tester.pumpAndSettle();
    expect(publicaciones.publicadas, isEmpty);
    expect(find.text('No se pudo publicar'), findsOneWidget);
  });
}
