import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:upsglam_movil/componentes/armazon_principal.dart';
import 'package:upsglam_movil/rutas/rutas.dart';
import 'package:upsglam_movil/tema/app_theme.dart';

/// Cuenta cuántas veces se crea la pantalla de la cámara, sin contar las
/// reconstrucciones del router.
class _Camara extends StatefulWidget {
  const _Camara({required this.alCrear, required this.hijo});

  final VoidCallback alCrear;
  final Widget hijo;

  @override
  State<_Camara> createState() => _CamaraState();
}

class _CamaraState extends State<_Camara> {
  @override
  void initState() {
    super.initState();
    widget.alCrear();
  }

  @override
  Widget build(BuildContext context) => widget.hijo;
}

void main() {
  late GoRouter router;
  var camarasAbiertas = 0;

  Widget pagina(String texto, {VoidCallback? alPulsar}) => Scaffold(
    body: Center(
      child: TextButton(onPressed: alPulsar, child: Text(texto)),
    ),
  );

  Future<void> abrir(WidgetTester tester) async {
    camarasAbiertas = 0;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final raiz = GlobalKey<NavigatorState>();
    router = GoRouter(
      navigatorKey: raiz,
      initialLocation: Rutas.inicio,
      routes: [
        StatefulShellRoute.indexedStack(
          parentNavigatorKey: raiz,
          builder: (_, _, pestanas) => ArmazonPrincipal(pestanas: pestanas),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: Rutas.inicio,
                  builder: (_, _) => pagina('Pantalla Inicio'),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: Rutas.perfil,
                  builder: (_, _) => pagina('Pantalla Perfil'),
                ),
              ],
            ),
          ],
        ),
        GoRoute(
          path: Rutas.camara,
          parentNavigatorKey: raiz,
          builder: (context, _) => _Camara(
            alCrear: () => camarasAbiertas++,
            hijo: pagina(
              'Pantalla Cámara',
              alPulsar: () => context.push(Rutas.publicar),
            ),
          ),
        ),
        GoRoute(
          path: Rutas.publicar,
          parentNavigatorKey: raiz,
          // Publicar termina con go, como la página real.
          builder: (context, _) => pagina(
            'Pantalla Publicar',
            alPulsar: () => context.go(Rutas.inicio),
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.claro, routerConfig: router),
    );
    await tester.pumpAndSettle();
  }

  Finder camara() => find.bySemanticsLabel('Cámara');

  testWidgets('la cámara se abre desde el menú', (tester) async {
    await abrir(tester);

    await tester.tap(camara());
    await tester.pumpAndSettle();

    expect(find.text('Pantalla Cámara'), findsOneWidget);
    expect(camarasAbiertas, 1);
  });

  testWidgets('un doble toque abre una sola cámara', (tester) async {
    await abrir(tester);

    await tester.tap(camara());
    await tester.tap(camara());
    await tester.pumpAndSettle();

    expect(camarasAbiertas, 1);
    router.pop();
    await tester.pumpAndSettle();
    // Con una sola cámara apilada, Atrás vuelve directo al inicio.
    expect(find.text('Pantalla Inicio'), findsOneWidget);
    expect(find.text('Pantalla Cámara'), findsNothing);
  });

  testWidgets('tras cerrar la cámara con Atrás se abre otra vez', (
    tester,
  ) async {
    await abrir(tester);

    await tester.tap(camara());
    await tester.pumpAndSettle();
    router.pop();
    await tester.pumpAndSettle();
    await tester.tap(camara());
    await tester.pumpAndSettle();

    expect(find.text('Pantalla Cámara'), findsOneWidget);
    expect(camarasAbiertas, 2);
  });

  testWidgets('tras publicar (go al inicio) la cámara se abre otra vez', (
    tester,
  ) async {
    await abrir(tester);

    await tester.tap(camara());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pantalla Cámara'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pantalla Publicar'));
    await tester.pumpAndSettle();
    expect(find.text('Pantalla Inicio'), findsOneWidget);

    await tester.tap(camara());
    await tester.pumpAndSettle();

    expect(find.text('Pantalla Cámara'), findsOneWidget);
    expect(camarasAbiertas, 2);
  });

  testWidgets('tras publicar, un doble toque sigue abriendo una sola cámara', (
    tester,
  ) async {
    await abrir(tester);
    await tester.tap(camara());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pantalla Cámara'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pantalla Publicar'));
    await tester.pumpAndSettle();
    camarasAbiertas = 0;

    await tester.tap(camara());
    await tester.tap(camara());
    await tester.pumpAndSettle();

    expect(camarasAbiertas, 1);
  });
}
