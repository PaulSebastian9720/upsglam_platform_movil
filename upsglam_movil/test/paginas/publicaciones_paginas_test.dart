import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/componentes/imagen_app.dart';
import 'package:upsglam_movil/componentes/tarjeta_publicacion.dart';
import 'package:upsglam_movil/modelos/cambio_publicacion.dart';
import 'package:upsglam_movil/modelos/evento_tiempo_real.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/modelos/perfil.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';
import 'package:upsglam_movil/paginas/comentarios/comentarios_page.dart';
import 'package:upsglam_movil/paginas/inicio/inicio_page.dart';
import 'package:upsglam_movil/paginas/mis_publicaciones/mis_publicaciones_page.dart';
import 'package:upsglam_movil/paginas/otro_perfil/otro_perfil_page.dart';
import 'package:upsglam_movil/paginas/perfil/perfil_page.dart';
import 'package:upsglam_movil/paginas/publicacion/publicacion_page.dart';
import 'package:upsglam_movil/repositorios/comentarios_repositorio.dart';
import 'package:upsglam_movil/repositorios/perfil_repositorio.dart';
import 'package:upsglam_movil/repositorios/procesamiento_repositorio.dart';
import 'package:upsglam_movil/repositorios/publicaciones_repositorio.dart';
import 'package:upsglam_movil/repositorios/seguidos_repositorio.dart';
import 'package:upsglam_movil/tema/app_theme.dart';

import '../repositorios_falsos.dart';

/// Publicaciones del feed con el texto «Foto n», de la más nueva a la más
/// antigua.
List<Publicacion> _feed(int cuantas) => [
  for (var i = 0; i < cuantas; i++) publicacionDe('f$i', texto: 'Foto $i'),
];

/// El widget `Semantics` con esa etiqueta, que envuelve al botón o a la foto.
Finder _etiqueta(String etiqueta) => find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.label == etiqueta,
);

void main() {
  late PublicacionesFalsas publicaciones;
  late ComentariosFalsos comentarios;
  late PerfilesFalsos perfiles;
  late SeguidosFalsos seguidos;

  setUp(() {
    publicaciones = PublicacionesFalsas();
    comentarios = ComentariosFalsos();
    perfiles = PerfilesFalsos();
    seguidos = SeguidosFalsos();
  });

  /// Una página sola, dentro de los repositorios falsos y un router simple.
  Future<void> abrir(WidgetTester tester, Widget pagina) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<PublicacionesRepositorio>.value(value: publicaciones),
          Provider<ComentariosRepositorio>.value(value: comentarios),
          Provider<PerfilRepositorio>.value(value: perfiles),
          Provider<SeguidosRepositorio>.value(value: seguidos),
          Provider<ProcesamientoRepositorio>.value(
            value: ProcesamientosFalsos(),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.claro,
          routerConfig: GoRouter(
            routes: [GoRoute(path: '/', builder: (_, _) => pagina)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('Inicio', () {
    testWidgets('pide la primera página sin cursor y muestra las tarjetas', (
      tester,
    ) async {
      publicaciones.lista.addAll(_feed(25));
      await abrir(tester, const InicioPage());
      expect(publicaciones.paginasInicio, [null]);
      expect(find.byType(TarjetaPublicacion), findsWidgets);
      expect(find.text('beto_r'), findsWidgets);
    });

    testWidgets('pide la página siguiente con el cursor al acercarse al final '
        'y no repite elementos', (tester) async {
      publicaciones.lista.addAll(_feed(25));
      await abrir(tester, const InicioPage());
      // Con la primera página (10) sin recorrer, no se pide otra.
      expect(publicaciones.paginasInicio, [null]);
      final vistos = <String>{};
      // Se recorre la lista de arriba abajo y se anota cada texto que se ve.
      for (var i = 0; i < 40; i++) {
        for (final t in tester.widgetList<Text>(find.byType(Text))) {
          final texto = t.textSpan?.toPlainText() ?? t.data ?? '';
          final m = RegExp(r'Foto (\d+)').firstMatch(texto);
          if (m != null) vistos.add(m.group(1)!);
        }
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
        await tester.pumpAndSettle();
      }
      expect(publicaciones.paginasInicio, [null, '10', '20']);
      expect(vistos, {for (var i = 0; i < 25; i++) '$i'});
    });

    testWidgets('una publicación repetida entre páginas se muestra una vez', (
      tester,
    ) async {
      publicaciones = _Repetidas(_feed(12));
      await abrir(tester, const InicioPage());
      tester.view.physicalSize = const Size(390, 12000);
      await tester.pumpAndSettle();
      expect(find.text('beto_r'), findsNWidgets(12));
    });

    testWidgets('sin publicaciones ofrece tomar una foto', (tester) async {
      await abrir(tester, const InicioPage());
      expect(
        find.text('Aún no hay publicaciones. Comparte la primera.'),
        findsOneWidget,
      );
      expect(find.text('Tomar una foto'), findsOneWidget);
    });

    testWidgets('si falla, ofrece reintentar y vuelve a pedir la primera '
        'página', (tester) async {
      publicaciones.fallo = const FalloApi(estado: 503);
      await abrir(tester, const InicioPage());
      expect(
        find.text('No se pudieron cargar las publicaciones'),
        findsOneWidget,
      );
      publicaciones
        ..fallo = null
        ..lista.add(publicacionDe('a', texto: 'Foto 0'));
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(publicaciones.paginasInicio, [null, null]);
      expect(find.textContaining('Foto 0', findRichText: true), findsOneWidget);
    });

    testWidgets('el me gusta se ve al instante y se confirma', (tester) async {
      publicaciones.lista.add(publicacionDe('a', meGusta: 5));
      final espera = publicaciones.esperaMeGusta = Completer<void>();
      await abrir(tester, const InicioPage());
      await tester.tap(_etiqueta('Me gusta, 5'));
      await tester.pump();
      expect(_etiqueta('Quitar me gusta, 6'), findsOneWidget);
      espera.complete();
      await tester.pumpAndSettle();
      expect(_etiqueta('Quitar me gusta, 6'), findsOneWidget);
      expect(publicaciones.llamadasMeGusta, [(id: 'a', dar: true)]);
    });

    testWidgets('si el servidor falla, el me gusta vuelve a como estaba', (
      tester,
    ) async {
      publicaciones.lista.add(publicacionDe('a', meGusta: 5));
      final espera = publicaciones.esperaMeGusta = Completer<void>();
      publicaciones.falloMeGusta = const FalloApi(estado: 503);
      await abrir(tester, const InicioPage());
      await tester.tap(_etiqueta('Me gusta, 5'));
      await tester.pump();
      expect(_etiqueta('Quitar me gusta, 6'), findsOneWidget);
      espera.complete();
      await tester.pumpAndSettle();
      expect(_etiqueta('Me gusta, 5'), findsOneWidget);
      expect(_etiqueta('Quitar me gusta, 6'), findsNothing);
    });

    testWidgets('lo que se publica aparece sin deslizar para actualizar', (
      tester,
    ) async {
      publicaciones.lista.add(publicacionDe('a', texto: 'Foto vieja'));
      await abrir(tester, const InicioPage());
      await publicaciones.publicar(procesamientoId: 'n1', texto: 'Foto nueva');
      await tester.pumpAndSettle();
      expect(publicaciones.paginasInicio, [null, null]);
      expect(
        find.textContaining('Foto nueva', findRichText: true),
        findsOneWidget,
      );
    });
  });

  group('Tiempo real', () {
    testWidgets('en Inicio, un me gusta y un comentario de otra persona se ven '
        'sin recargar', (tester) async {
      publicaciones.lista.add(
        publicacionDe('a', meGusta: 3, comentarios: 1, texto: 'Hola'),
      );
      await abrir(tester, const InicioPage());
      expect(_etiqueta('Me gusta, 3'), findsOneWidget);
      expect(_etiqueta('Ver 1 comentarios'), findsOneWidget);
      publicaciones.emitir(
        const CambioPublicacion(publicacionId: 'a', meGusta: 4, comentarios: 2),
      );
      await tester.pumpAndSettle();
      expect(_etiqueta('Me gusta, 4'), findsOneWidget);
      expect(_etiqueta('Ver 2 comentarios'), findsOneWidget);
      expect(publicaciones.paginasInicio, [null]);
    });

    testWidgets('en Inicio, al reconectar se vuelve a pedir la lista', (
      tester,
    ) async {
      publicaciones.lista.add(publicacionDe('a', meGusta: 3));
      await abrir(tester, const InicioPage());
      publicaciones.lista[0] = publicaciones.lista[0].copyWith(meGusta: 8);
      publicaciones.reconectar();
      await tester.pumpAndSettle();
      expect(publicaciones.paginasInicio, [null, null]);
      expect(_etiqueta('Me gusta, 8'), findsOneWidget);
    });

    testWidgets('en Ver publicación, el me gusta y el número de comentarios '
        'cambian solos', (tester) async {
      publicaciones.lista.add(publicacionDe('a', meGusta: 3, comentarios: 0));
      await abrir(tester, const PublicacionPage(id: 'a'));
      publicaciones.emitir(
        const CambioPublicacion(publicacionId: 'a', meGusta: 5, comentarios: 1),
      );
      await tester.pumpAndSettle();
      expect(_etiqueta('Me gusta, 5'), findsOneWidget);
      expect(_etiqueta('Ver 1 comentarios'), findsOneWidget);
    });

    testWidgets('en la hoja, un comentario de otra persona aparece y uno '
        'eliminado desaparece', (tester) async {
      comentarios.lista.add(comentarioDe('c0', texto: 'primero'));
      await abrir(
        tester,
        const Scaffold(
          body: SizedBox.expand(child: ComentariosPage(id: 'p1')),
        ),
      );
      comentarios.emitir(
        ComentarioNuevoRemoto(
          'p1',
          2,
          comentarioDe('r1', texto: '[prueba] desde otra sesión'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('[prueba] desde otra sesión'), findsOneWidget);
      expect(find.text('primero'), findsOneWidget);

      comentarios.emitir(const ComentarioEliminadoRemoto('p1', 1, 'r1'));
      comentarios.emitir(const ComentarioEliminadoRemoto('p1', 0, 'c0'));
      await tester.pumpAndSettle();
      expect(find.text('[prueba] desde otra sesión'), findsNothing);
      expect(find.text('primero'), findsNothing);
    });

    testWidgets('en la hoja, mi comentario y su evento se muestran una vez', (
      tester,
    ) async {
      await abrir(
        tester,
        const Scaffold(
          body: SizedBox.expand(child: ComentariosPage(id: 'p1')),
        ),
      );
      await tester.enterText(find.byType(TextField), '[prueba] mío');
      await tester.pump();
      await tester.tap(find.byTooltip('Enviar comentario'));
      await tester.pumpAndSettle();
      comentarios.emitir(
        ComentarioNuevoRemoto(
          'p1',
          1,
          comentarioDe('nuevo-1', autor: autorPropio, texto: '[prueba] mío'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('[prueba] mío'), findsOneWidget);
    });

    testWidgets('en la hoja, al eliminarse el único comentario aparece el '
        'estado vacío', (tester) async {
      comentarios.lista.add(comentarioDe('c0', texto: 'el único'));
      await abrir(
        tester,
        const Scaffold(
          body: SizedBox.expand(child: ComentariosPage(id: 'p1')),
        ),
      );
      expect(
        find.text('Aún no hay comentarios. Escribe el primero.'),
        findsNothing,
      );
      comentarios.emitir(const ComentarioEliminadoRemoto('p1', 0, 'c0'));
      await tester.pumpAndSettle();
      expect(find.text('el único'), findsNothing);
      expect(
        find.text('Aún no hay comentarios. Escribe el primero.'),
        findsOneWidget,
      );
    });

    testWidgets('en la hoja, al eliminarse el propio y el último ajeno aparece '
        'el estado vacío', (tester) async {
      comentarios.lista.add(comentarioDe('c0', texto: 'ajeno'));
      await abrir(
        tester,
        const Scaffold(
          body: SizedBox.expand(child: ComentariosPage(id: 'p1')),
        ),
      );
      await tester.enterText(find.byType(TextField), '[prueba] mío');
      await tester.pump();
      await tester.tap(find.byTooltip('Enviar comentario'));
      await tester.pumpAndSettle();
      expect(find.text('[prueba] mío'), findsOneWidget);

      comentarios.emitir(const ComentarioEliminadoRemoto('p1', 1, 'c0'));
      await tester.pumpAndSettle();
      expect(
        find.text('Aún no hay comentarios. Escribe el primero.'),
        findsNothing,
      );
      comentarios.emitir(const ComentarioEliminadoRemoto('p1', 0, 'nuevo-1'));
      await tester.pumpAndSettle();
      expect(find.text('[prueba] mío'), findsNothing);
      expect(
        find.text('Aún no hay comentarios. Escribe el primero.'),
        findsOneWidget,
      );
    });

    testWidgets('en la hoja vacía, un comentario que llega por evento se ve y '
        'quita el estado vacío', (tester) async {
      await abrir(
        tester,
        const Scaffold(
          body: SizedBox.expand(child: ComentariosPage(id: 'p1')),
        ),
      );
      expect(
        find.text('Aún no hay comentarios. Escribe el primero.'),
        findsOneWidget,
      );
      comentarios.emitir(
        ComentarioNuevoRemoto(
          'p1',
          1,
          comentarioDe('r1', texto: '[prueba] llegó solo'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('[prueba] llegó solo'), findsOneWidget);
      expect(
        find.text('Aún no hay comentarios. Escribe el primero.'),
        findsNothing,
      );

      comentarios.emitir(const ComentarioEliminadoRemoto('p1', 0, 'r1'));
      await tester.pumpAndSettle();
      expect(find.text('[prueba] llegó solo'), findsNothing);
      expect(
        find.text('Aún no hay comentarios. Escribe el primero.'),
        findsOneWidget,
      );
    });

    testWidgets('en la hoja, al reconectar se vuelve a pedir la primera '
        'página', (tester) async {
      comentarios.lista.add(comentarioDe('c0', texto: 'primero'));
      await abrir(
        tester,
        const Scaffold(
          body: SizedBox.expand(child: ComentariosPage(id: 'p1')),
        ),
      );
      comentarios.lista.add(comentarioDe('c1', texto: 'llegó sin aviso'));
      comentarios.reconectar();
      await tester.pumpAndSettle();
      expect(comentarios.paginas, [null, null]);
      expect(find.text('llegó sin aviso'), findsOneWidget);
    });
  });

  group('Ver publicación', () {
    testWidgets('muestra la publicación y su me gusta se revierte si falla', (
      tester,
    ) async {
      publicaciones.lista.add(publicacionDe('a', meGusta: 3, texto: 'Hola'));
      publicaciones.falloMeGusta = const FalloApi(estado: 500);
      await abrir(tester, const PublicacionPage(id: 'a'));
      expect(find.textContaining('Hola', findRichText: true), findsOneWidget);
      await tester.tap(_etiqueta('Me gusta, 3'));
      await tester.pumpAndSettle();
      expect(_etiqueta('Me gusta, 3'), findsOneWidget);
    });

    testWidgets('una publicación que ya no existe lo dice', (tester) async {
      await abrir(tester, const PublicacionPage(id: 'x'));
      expect(
        find.text('Esta publicación ya no está disponible'),
        findsOneWidget,
      );
    });

    testWidgets('si no carga, ofrece reintentar', (tester) async {
      publicaciones.lista.add(publicacionDe('a'));
      publicaciones.fallo = const FalloApi(estado: 500);
      await abrir(tester, const PublicacionPage(id: 'a'));
      expect(find.text('No se pudo cargar la publicación'), findsOneWidget);
      publicaciones.fallo = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('No se pudo cargar la publicación'), findsNothing);
    });
  });

  group('Perfil propio', () {
    List<Publicacion> mias(int cuantas) => [
      for (var i = 0; i < cuantas; i++)
        publicacionDe('m$i', autor: autorPropio, privada: i == 1),
    ];

    testWidgets('pide mis publicaciones por página, con cursor', (
      tester,
    ) async {
      publicaciones.lista.addAll(mias(40));
      await abrir(tester, const PerfilPage());
      expect(publicaciones.paginasUsuario.first, 'yo-id:');
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(publicaciones.paginasUsuario.take(2), ['yo-id:', 'yo-id:18']);
    });

    testWidgets('la privada lleva su marca y entra en la cuadrícula', (
      tester,
    ) async {
      publicaciones.lista.addAll(mias(3));
      await abrir(tester, const PerfilPage());
      expect(find.byType(ImagenApp), findsNWidgets(3));
      expect(_etiqueta('Privada'), findsOneWidget);
    });

    testWidgets('sin publicaciones lo dice y ofrece tomar una foto', (
      tester,
    ) async {
      await abrir(tester, const PerfilPage());
      expect(find.text('Aún no tienes publicaciones'), findsOneWidget);
      expect(find.text('Tomar una foto'), findsOneWidget);
    });

    testWidgets('si falla, ofrece reintentar esa lista', (tester) async {
      publicaciones.fallo = const FalloApi(estado: 500);
      await abrir(tester, const PerfilPage());
      expect(
        find.text('No se pudieron cargar tus publicaciones'),
        findsOneWidget,
      );
      publicaciones
        ..fallo = null
        ..lista.addAll(mias(2));
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.byType(ImagenApp), findsNWidgets(2));
    });

    testWidgets('publicar vuelve a pedir la cuadrícula desde el principio', (
      tester,
    ) async {
      publicaciones.lista.addAll(mias(2));
      await abrir(tester, const PerfilPage());
      await publicaciones.publicar(procesamientoId: 'n1', texto: '');
      await tester.pumpAndSettle();
      expect(publicaciones.paginasUsuario, ['yo-id:', 'yo-id:']);
      expect(find.byType(ImagenApp), findsNWidgets(3));
    });
  });

  group('Perfil de otra persona', () {
    setUp(() {
      perfiles.otros['otro-id'] = const Perfil(
        id: 'otro-id',
        usuario: 'beto_r',
      );
    });

    testWidgets('pide sus publicaciones por página y no ve las privadas', (
      tester,
    ) async {
      publicaciones.lista.addAll([
        for (var i = 0; i < 25; i++) publicacionDe('o$i', privada: i == 3),
      ]);
      await abrir(tester, const OtroPerfilPage(id: 'otro-id'));
      expect(publicaciones.paginasUsuario.first, 'otro-id:');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -4000));
      await tester.pumpAndSettle();
      expect(publicaciones.paginasUsuario, ['otro-id:', 'otro-id:18']);
      expect(find.byType(ImagenApp), findsWidgets);
    });

    testWidgets('sin publicaciones lo dice', (tester) async {
      await abrir(tester, const OtroPerfilPage(id: 'otro-id'));
      expect(find.text('Aún no hay publicaciones'), findsOneWidget);
    });
  });

  group('Mis publicaciones', () {
    setUp(() {
      publicaciones.lista.addAll([
        publicacionDe('m0', autor: autorPropio, texto: 'primera'),
        publicacionDe('m1', autor: autorPropio, texto: 'segunda'),
      ]);
    });

    testWidgets('lista las mías con su botón de privacidad', (tester) async {
      await abrir(tester, const MisPublicacionesPage());
      expect(publicaciones.paginasUsuario, ['yo-id:']);
      expect(find.byTooltip('Pública, hacer privada: primera'), findsOneWidget);
    });

    testWidgets('cambiar la privacidad se ve al instante, no recarga y se '
        'deshace si falla', (tester) async {
      await abrir(tester, const MisPublicacionesPage());
      publicaciones.falloEscritura = const FalloApi(estado: 503);
      await tester.tap(find.byTooltip('Pública, hacer privada: primera'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Pública, hacer privada: primera'), findsOneWidget);
      publicaciones.falloEscritura = null;
      await tester.tap(find.byTooltip('Pública, hacer privada: primera'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Privada, hacer pública: primera'), findsOneWidget);
      expect(publicaciones.paginasUsuario, ['yo-id:']);
    });

    testWidgets('eliminar o editar desde otra pantalla vuelve a pedir la '
        'lista', (tester) async {
      await abrir(tester, const MisPublicacionesPage());
      await publicaciones.eliminar('m0');
      await tester.pumpAndSettle();
      expect(publicaciones.paginasUsuario, ['yo-id:', 'yo-id:']);
      expect(find.byTooltip('Pública, hacer privada: primera'), findsNothing);
      expect(find.byTooltip('Pública, hacer privada: segunda'), findsOneWidget);
    });

    testWidgets('sin publicaciones lo dice', (tester) async {
      publicaciones.lista.clear();
      await abrir(tester, const MisPublicacionesPage());
      expect(find.text('Aún no tienes publicaciones'), findsOneWidget);
    });

    testWidgets('si falla, ofrece reintentar', (tester) async {
      publicaciones.fallo = const FalloApi(estado: 500);
      await abrir(tester, const MisPublicacionesPage());
      expect(find.text('No pudimos cargar tus publicaciones'), findsOneWidget);
      publicaciones.fallo = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Pública, hacer privada: primera'), findsOneWidget);
    });
  });

  group('Comentarios', () {
    Future<void> abrirHoja(WidgetTester tester) => abrir(
      tester,
      const Scaffold(
        body: SizedBox.expand(child: ComentariosPage(id: 'p1')),
      ),
    );

    testWidgets('pide la primera página sin cursor, del más antiguo al más '
        'nuevo', (tester) async {
      comentarios.lista.addAll([
        comentarioDe('c0', texto: 'primero'),
        comentarioDe('c1', texto: 'segundo'),
      ]);
      await abrirHoja(tester);
      expect(comentarios.paginas, [null]);
      expect(
        tester.getTopLeft(find.text('primero')).dy,
        lessThan(tester.getTopLeft(find.text('segundo')).dy),
      );
    });

    testWidgets('pide la página siguiente al llegar al final', (tester) async {
      comentarios.lista.addAll([
        for (var i = 0; i < 45; i++)
          comentarioDe('c$i', texto: 'comentario $i'),
      ]);
      await abrirHoja(tester);
      expect(comentarios.paginas, [null]);
      for (var i = 0; i < 12; i++) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
        await tester.pumpAndSettle();
      }
      expect(comentarios.paginas, [null, '20', '40']);
    });

    testWidgets('sin comentarios invita a escribir el primero', (tester) async {
      await abrirHoja(tester);
      expect(
        find.text('Aún no hay comentarios. Escribe el primero.'),
        findsOneWidget,
      );
    });

    testWidgets('si falla, ofrece reintentar', (tester) async {
      comentarios.fallo = const FalloApi(estado: 500);
      await abrirHoja(tester);
      expect(
        find.text('No se pudieron cargar los comentarios'),
        findsOneWidget,
      );
      comentarios
        ..fallo = null
        ..lista.add(comentarioDe('c0', texto: 'hola'));
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('hola'), findsOneWidget);
    });

    testWidgets('al comentar, el comentario aparece y el campo se vacía', (
      tester,
    ) async {
      comentarios.lista.add(comentarioDe('c0', texto: 'hola'));
      await abrirHoja(tester);
      await tester.enterText(find.byType(TextField), '[prueba] mi comentario');
      await tester.pump();
      await tester.tap(find.byTooltip('Enviar comentario'));
      await tester.pumpAndSettle();
      expect(comentarios.enviados, ['[prueba] mi comentario']);
      expect(find.text('[prueba] mi comentario'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '',
      );
    });

    testWidgets('en una hoja vacía, el primer comentario reemplaza el aviso', (
      tester,
    ) async {
      await abrirHoja(tester);
      await tester.enterText(find.byType(TextField), '[prueba] primero');
      await tester.pump();
      await tester.tap(find.byTooltip('Enviar comentario'));
      await tester.pumpAndSettle();
      expect(find.text('[prueba] primero'), findsOneWidget);
      expect(
        find.text('Aún no hay comentarios. Escribe el primero.'),
        findsNothing,
      );
    });

    testWidgets('si el servidor lo rechaza, el aviso se ve dentro de la hoja y '
        'el texto se conserva', (tester) async {
      comentarios.falloEscritura = const FalloApi(estado: 404);
      await abrirHoja(tester);
      await tester.enterText(find.byType(TextField), '[prueba] texto');
      await tester.pump();
      await tester.tap(find.byTooltip('Enviar comentario'));
      await tester.pumpAndSettle();
      expect(find.text('No se pudo enviar el comentario'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '[prueba] texto',
      );
    });

    testWidgets('con la hoja abierta sobre otra pantalla, el aviso no queda '
        'tapado por la hoja', (tester) async {
      comentarios.falloEscritura = const FalloApi(
        alerta: TipoAlerta.sinConexion,
      );
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        Provider<ComentariosRepositorio>.value(
          value: comentarios,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => const ComentariosPage(id: 'p1'),
                  ),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '[prueba] texto');
      await tester.pump();
      await tester.tap(find.byTooltip('Enviar comentario'));
      await tester.pumpAndSettle();
      // Visible y tocable: ni la hoja ni su fondo lo cubren.
      expect(
        find.text('No se pudo enviar el comentario').hitTestable(),
        findsOneWidget,
      );
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('el aviso desaparece al editar el texto y al enviar bien', (
      tester,
    ) async {
      comentarios.falloEscritura = const FalloApi(estado: 503);
      await abrirHoja(tester);
      await tester.enterText(find.byType(TextField), '[prueba] a');
      await tester.pump();
      await tester.tap(find.byTooltip('Enviar comentario'));
      await tester.pumpAndSettle();
      expect(find.text('No se pudo enviar el comentario'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '[prueba] ab');
      await tester.pump();
      expect(find.text('No se pudo enviar el comentario'), findsNothing);
      await tester.tap(find.byTooltip('Enviar comentario'));
      await tester.pumpAndSettle();
      expect(find.text('No se pudo enviar el comentario'), findsOneWidget);
      comentarios.falloEscritura = null;
      await tester.tap(find.byTooltip('Enviar comentario'));
      await tester.pumpAndSettle();
      expect(find.text('No se pudo enviar el comentario'), findsNothing);
      expect(find.text('[prueba] ab'), findsOneWidget);
    });

    testWidgets('un doble toque en Enviar envía una sola vez', (tester) async {
      comentarios.espera = Completer<void>();
      await abrirHoja(tester);
      await tester.enterText(find.byType(TextField), '[prueba] uno');
      await tester.pump();
      await tester.tap(find.byTooltip('Enviar comentario'));
      await tester.pump();
      await tester.tap(
        find.byTooltip('Enviar comentario'),
        warnIfMissed: false,
      );
      await tester.pump();
      comentarios.espera!.complete();
      await tester.pumpAndSettle();
      expect(comentarios.enviados, hasLength(1));
    });
  });
}

/// Un Inicio cuya segunda página repite la última publicación de la primera,
/// como ocurriría si alguien publicó entre dos peticiones.
class _Repetidas extends PublicacionesFalsas {
  _Repetidas(List<Publicacion> todas) : super(publicaciones: todas);

  @override
  Future<Pagina<Publicacion>> inicio({String? cursor, int? limite}) async {
    paginasInicio.add(cursor);
    return switch (cursor) {
      null => Pagina(
        elementos: lista.sublist(0, 10),
        siguienteCursor: 'dos',
        hayMas: true,
      ),
      _ => Pagina(elementos: lista.sublist(9)),
    };
  }
}
