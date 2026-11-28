import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/perfil.dart';
import 'package:upsglam_movil/paginas/editar_perfil/editar_perfil_page.dart';
import 'package:upsglam_movil/paginas/seguidores/seguidores_page.dart';
import 'package:upsglam_movil/repositorios/fotos_repositorio.dart';
import 'package:upsglam_movil/repositorios/perfil_repositorio.dart';
import 'package:upsglam_movil/repositorios/seguidos_repositorio.dart';
import 'package:upsglam_movil/utilidades/validadores.dart';

import '../fotos_falsas.dart';
import '../repositorios_falsos.dart';

Perfil _persona(String id, {bool loSigo = false}) =>
    Perfil(id: id, usuario: 'u_$id', loSigo: loSigo);

void main() {
  late PerfilesFalsos perfiles;
  late SeguidosFalsos seguidos;
  late FotosFalsas fotos;

  Future<void> abrir(WidgetTester tester, Widget pagina) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<PerfilRepositorio>.value(value: perfiles),
          Provider<SeguidosRepositorio>.value(value: seguidos),
          Provider<FotosRepositorio>.value(value: fotos),
        ],
        child: MaterialApp(home: pagina),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    perfiles = PerfilesFalsos();
    seguidos = SeguidosFalsos();
    fotos = FotosFalsas();
  });

  group('Seguidores', () {
    testWidgets('lista a las personas que me siguen y alterna el botón', (
      tester,
    ) async {
      seguidos = SeguidosFalsos(seguidores: [_persona('a'), _persona('b')]);
      await abrir(tester, const SeguidoresPage());
      expect(find.text('u_a'), findsOneWidget);
      expect(find.text('u_b'), findsOneWidget);
      expect(find.byType(FilledButton), findsNWidgets(2));
      await tester.tap(find.byType(FilledButton).first);
      await tester.pumpAndSettle();
      expect(find.byType(OutlinedButton), findsOneWidget);
      expect(find.byType(FilledButton), findsOneWidget);
      expect(seguidos.llamadas, contains('seguir:a'));
    });

    testWidgets('si falla seguir, el botón vuelve a como estaba', (
      tester,
    ) async {
      seguidos = SeguidosFalsos(seguidores: [_persona('a')])
        ..fallo = const FalloApi(estado: 503);
      await abrir(tester, const SeguidoresPage());
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNothing);
    });

    testWidgets('sin seguidores muestra el estado vacío', (tester) async {
      await abrir(tester, const SeguidoresPage());
      expect(find.text('Aún no te sigue nadie'), findsOneWidget);
    });

    testWidgets('pide más páginas al llegar al final de la lista', (
      tester,
    ) async {
      seguidos = SeguidosFalsos(
        seguidores: [for (var i = 0; i < 45; i++) _persona('p$i')],
      );
      await abrir(tester, const SeguidoresPage());
      expect(seguidos.llamadas.where((l) => l.startsWith('seguidores')), [
        'seguidores:null',
      ]);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(seguidos.llamadas, contains('seguidores:20'));
    });
  });

  group('Editar perfil', () {
    testWidgets('muestra los datos del perfil propio', (tester) async {
      await abrir(tester, const EditarPerfilPage());
      expect(find.text('Ana Paz'), findsOneWidget);
      expect(find.text('ana_p'), findsOneWidget);
      expect(find.text('ana@correo.com'), findsOneWidget);
    });

    testWidgets('si no carga, ofrece reintentar', (tester) async {
      perfiles.fallo = const FalloApi(estado: 503);
      await abrir(tester, const EditarPerfilPage());
      expect(find.text('No pudimos cargar tu perfil'), findsOneWidget);
      perfiles.fallo = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Ana Paz'), findsOneWidget);
    });

    testWidgets('un nombre que el servidor rechaza se avisa bajo el campo', (
      tester,
    ) async {
      await abrir(tester, const EditarPerfilPage());
      perfiles.fallo = const FalloApi(estado: 422, campo: 'nombre');
      // Cambia a un nombre válido localmente para llegar al servidor.
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      expect(find.text(Validadores.datoRechazado), findsOneWidget);
    });

    testWidgets('sin conexión al guardar muestra la alerta', (tester) async {
      await abrir(tester, const EditarPerfilPage());
      perfiles.fallo = const FalloApi(alerta: TipoAlerta.sinConexion);
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      expect(find.byType(AppAlerta), findsOneWidget);
      expect(find.text('No hay conexión'), findsOneWidget);
    });

    testWidgets('cambiar la foto la sube y la alerta pide otra si es grande', (
      tester,
    ) async {
      await abrir(tester, const EditarPerfilPage());
      fotos.alElegir = () => const Foto(ruta: 'a.webp');
      perfiles.fallo = const FalloApi(
        estado: 413,
        alerta: TipoAlerta.fotoMuyGrande,
      );
      await tester.tap(find.bySemanticsLabel('Cambiar foto'));
      await tester.pumpAndSettle();
      expect(find.text('La foto es muy grande'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(perfiles.avatares, hasLength(1));
    });
  });
}
