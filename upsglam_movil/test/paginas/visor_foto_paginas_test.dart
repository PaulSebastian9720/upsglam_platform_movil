import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:upsglam_movil/componentes/boton_redondo.dart';
import 'package:upsglam_movil/componentes/imagen_app.dart';
import 'package:upsglam_movil/componentes/visor_imagen.dart';
import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';
import 'package:upsglam_movil/paginas/editar_publicacion/editar_publicacion_page.dart';
import 'package:upsglam_movil/paginas/publicar/publicar_page.dart';
import 'package:upsglam_movil/repositorios/publicaciones_repositorio.dart';

import '../repositorios_falsos.dart';

const _foto = 'assets/imagenes/filtros/laplaciano.webp';

/// Abre [pagina] en un teléfono de 390 × 844 con las publicaciones falsas.
Future<void> _abrir(
  WidgetTester tester,
  PublicacionesFalsas publicaciones,
  Widget pagina,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Provider<PublicacionesRepositorio>.value(
      value: publicaciones,
      child: MaterialApp.router(
        routerConfig: GoRouter(
          routes: [GoRoute(path: '/', builder: (_, _) => pagina)],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Nueva publicación: tocar la foto abre el visor con zoom', (
    tester,
  ) async {
    await _abrir(
      tester,
      PublicacionesFalsas(),
      const PublicarPage(
        foto: Foto(ruta: _foto, filtro: Filtro.ups, procesamientoId: 'n1'),
      ),
    );
    expect(find.byType(VisorImagen), findsNothing);

    await tester.tap(find.byType(ImagenApp));
    await tester.pumpAndSettle();

    expect(find.byType(VisorImagen), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    final visor = tester.widget<Image>(
      find.descendant(
        of: find.byType(InteractiveViewer),
        matching: find.byType(Image),
      ),
    );
    expect(visor.image, isA<AssetImage>());
    expect((visor.image as AssetImage).assetName, _foto);
    expect(visor.fit, BoxFit.contain);

    await tester.tap(find.byType(BotonRedondo));
    await tester.pumpAndSettle();
    expect(find.byType(VisorImagen), findsNothing);
  });

  testWidgets('Editar publicación: tocar la foto abre el visor con zoom', (
    tester,
  ) async {
    final base = publicacionDe(
      'p1',
      autor: autorPropio,
      texto: '[prueba] hola',
    );
    final publicaciones = PublicacionesFalsas(
      publicaciones: [
        Publicacion(
          id: base.id,
          autor: base.autor,
          imagen: _foto,
          filtro: base.filtro,
          creada: base.creada,
          texto: base.texto,
        ),
      ],
    );
    await _abrir(tester, publicaciones, const EditarPublicacionPage(id: 'p1'));
    expect(find.byType(VisorImagen), findsNothing);

    await tester.tap(find.byType(ImagenApp));
    await tester.pumpAndSettle();

    expect(find.byType(VisorImagen), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    final visor = tester.widget<Image>(
      find.descendant(
        of: find.byType(InteractiveViewer),
        matching: find.byType(Image),
      ),
    );
    expect((visor.image as AssetImage).assetName, _foto);

    await tester.tap(find.byType(BotonRedondo));
    await tester.pumpAndSettle();
    expect(find.byType(VisorImagen), findsNothing);
  });
}
