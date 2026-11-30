import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/modelos/cambio_publicacion.dart';
import 'package:upsglam_movil/modelos/evento_tiempo_real.dart';
import 'package:upsglam_movil/paginas/comentarios/comentarios_controller.dart';
import 'package:upsglam_movil/paginas/inicio/inicio_controller.dart';
import 'package:upsglam_movil/paginas/publicacion/publicacion_controller.dart';

import '../repositorios_falsos.dart';

/// Deja pasar los eventos de los flujos pendientes.
Future<void> _pasar() => Future<void>.delayed(Duration.zero);

void main() {
  late PublicacionesFalsas publicaciones;
  late PerfilesFalsos perfiles;
  late SeguidosFalsos seguidos;

  setUp(() {
    publicaciones = PublicacionesFalsas(
      publicaciones: [
        publicacionDe('a', meGusta: 5, comentarios: 2),
        publicacionDe('b', meGusta: 2, meGustaMio: true),
      ],
    );
    perfiles = PerfilesFalsos();
    seguidos = SeguidosFalsos();
  });

  group('InicioController con tiempo real', () {
    late InicioController inicio;

    setUp(() => inicio = InicioController(publicaciones, perfiles, seguidos));
    tearDown(() => inicio.dispose());

    test('un me gusta de otra persona cambia el total y conserva el '
        'mío', () async {
      final b = publicacionDe('b', meGusta: 2, meGustaMio: true);
      publicaciones.emitir(
        const CambioPublicacion(publicacionId: 'b', meGusta: 7),
      );
      await _pasar();
      expect(inicio.visible(b).meGusta, 7);
      expect(inicio.visible(b).meGustaMio, isTrue);
    });

    test('un comentario nuevo o eliminado cambia el número de '
        'comentarios', () async {
      final a = publicacionDe('a', comentarios: 2);
      publicaciones.emitir(
        const CambioPublicacion(publicacionId: 'a', comentarios: 3),
      );
      await _pasar();
      expect(inicio.visible(a).comentarios, 3);
      publicaciones.emitir(
        const CambioPublicacion(publicacionId: 'a', comentarios: 2),
      );
      await _pasar();
      expect(inicio.visible(a).comentarios, 2);
    });

    test('el cambio también llega a una publicación ya tocada desde '
        'aquí', () async {
      final a = publicacionDe('a', meGusta: 5);
      await inicio.alternarMeGusta(a);
      expect(inicio.visible(a).meGusta, 6);
      publicaciones.emitir(
        const CambioPublicacion(publicacionId: 'a', meGusta: 9),
      );
      await _pasar();
      expect(inicio.visible(a).meGusta, 9);
      expect(inicio.visible(a).meGustaMio, isTrue);
    });

    test('mientras un me gusta mío está en camino ignora los cambios del '
        'total, pero no los comentarios', () async {
      final a = publicacionDe('a', meGusta: 5);
      final espera = publicaciones.esperaMeGusta = Completer<void>();
      final futuro = inicio.alternarMeGusta(a);
      publicaciones.emitir(
        const CambioPublicacion(
          publicacionId: 'a',
          meGusta: 99,
          comentarios: 4,
        ),
      );
      await _pasar();
      expect(inicio.visible(a).meGusta, 6);
      expect(inicio.visible(a).comentarios, 4);
      espera.complete();
      await futuro;
      expect(inicio.visible(a).meGusta, 6);
      expect(inicio.visible(a).meGustaMio, isTrue);
    });

    test(
      'al reconectar descarta lo anotado y vuelve a pedir la lista',
      () async {
        final a = publicacionDe('a', meGusta: 5);
        publicaciones.emitir(
          const CambioPublicacion(publicacionId: 'a', meGusta: 9),
        );
        await _pasar();
        expect(inicio.visible(a).meGusta, 9);
        publicaciones.reconectar();
        await _pasar();
        expect(inicio.visible(a).meGusta, 5);
      },
    );

    test('al cerrar la pantalla deja de escuchar los cambios', () async {
      final otro = InicioController(publicaciones, perfiles, seguidos)
        ..dispose();
      // Si siguiera escuchando, avisaría a un controlador ya cerrado.
      publicaciones.emitir(
        const CambioPublicacion(publicacionId: 'a', meGusta: 9),
      );
      publicaciones.reconectar();
      await _pasar();
      expect(otro.visible(publicacionDe('a', meGusta: 5)).meGusta, 5);
    });
  });

  group('InicioController con publicaciones nuevas', () {
    late InicioController inicio;

    setUp(() => inicio = InicioController(publicaciones, perfiles, seguidos));
    tearDown(() => inicio.dispose());

    test('empieza sin avisos', () {
      expect(inicio.nuevas, 0);
    });

    test('cuenta las publicaciones nuevas de otras personas', () async {
      publicaciones.emitirNueva('n1');
      await _pasar();
      expect(inicio.nuevas, 1);
      publicaciones.emitirNueva('n2', autorId: 'u3');
      await _pasar();
      expect(inicio.nuevas, 2);
    });

    test('avisa a quien escucha cada vez que cambia el número', () async {
      var avisos = 0;
      inicio.addListener(() => avisos++);
      publicaciones.emitirNueva('n1');
      await _pasar();
      expect(avisos, 1);
    });

    test('ignora una publicación de mi propia cuenta', () async {
      publicaciones.emitirNueva('mia', autorId: perfiles.miId);
      await _pasar();
      expect(inicio.nuevas, 0);
    });

    test('no cuenta dos veces el mismo id', () async {
      var avisos = 0;
      inicio.addListener(() => avisos++);
      publicaciones.emitirNueva('n1');
      publicaciones.emitirNueva('n1');
      await _pasar();
      expect(inicio.nuevas, 1);
      expect(avisos, 1);
    });

    test('recargar descarta los avisos y vuelve a pedir la primera '
        'página', () async {
      await inicio.pagina(null);
      publicaciones.emitirNueva('n1');
      publicaciones.emitirNueva('n2');
      await _pasar();
      expect(inicio.nuevas, 2);
      await inicio.recargar();
      expect(inicio.nuevas, 0);
    });

    test('tras recargar, un aviso nuevo vuelve a contar', () async {
      publicaciones.emitirNueva('n1');
      await _pasar();
      await inicio.recargar();
      publicaciones.emitirNueva('n1');
      await _pasar();
      expect(inicio.nuevas, 1);
    });

    test('al reconectar el tiempo real no queda un aviso fantasma', () async {
      publicaciones.emitirNueva('n1');
      await _pasar();
      expect(inicio.nuevas, 1);
      publicaciones.reconectar();
      await _pasar();
      expect(inicio.nuevas, 0);
    });

    test(
      'un aviso de una publicación que la lista ya trajo no cuenta',
      () async {
        await inicio.pagina(null); // trae «a» y «b»
        publicaciones.emitirNueva('a');
        await _pasar();
        expect(inicio.nuevas, 0);
      },
    );

    test('un aviso anotado antes de que la lista lo traiga se quita al '
        'cargarla', () async {
      publicaciones.emitirNueva('b');
      await _pasar();
      expect(inicio.nuevas, 1);
      await inicio.pagina(null);
      expect(inicio.nuevas, 0);
    });

    test(
      'un aviso de otra publicación se conserva al cargar una página',
      () async {
        publicaciones.emitirNueva('n1');
        await _pasar();
        await inicio.pagina(null);
        expect(inicio.nuevas, 1);
      },
    );

    test('los avisos se acumulan aunque Inicio no esté a la vista, porque '
        'viven en el controlador', () async {
      // Otra pestaña abierta no cierra el controlador de Inicio.
      for (var i = 0; i < 3; i++) {
        publicaciones.emitirNueva('n$i');
      }
      await _pasar();
      expect(inicio.nuevas, 3);
    });

    test('un controlador nuevo, como el de otra sesión, empieza sin '
        'avisos', () async {
      publicaciones.emitirNueva('n1');
      await _pasar();
      inicio.dispose();
      inicio = InicioController(publicaciones, perfiles, seguidos);
      expect(inicio.nuevas, 0);
    });

    test('al cerrar la pantalla deja de escuchar los avisos', () async {
      final otro = InicioController(publicaciones, perfiles, seguidos)
        ..dispose();
      publicaciones.emitirNueva('n1');
      await _pasar();
      expect(otro.nuevas, 0);
    });

    testWidgets('recargar al deslizar espera al menos el tiempo mínimo', (
      tester,
    ) async {
      var terminada = false;
      unawaited(inicio.recargarDeslizando().then((_) => terminada = true));
      await tester.pump(InicioController.recargaMinima * 0.9);
      expect(terminada, isFalse);
      await tester.pump(InicioController.recargaMinima * 0.2);
      expect(terminada, isTrue);
    });
  });

  group('PublicacionController con tiempo real', () {
    late PublicacionController control;

    setUp(() async {
      control = PublicacionController(publicaciones, 'a');
      await control.cargar();
    });
    tearDown(() => control.dispose());

    test('un me gusta de otra persona cambia el total y conserva el '
        'mío', () async {
      publicaciones.emitir(
        const CambioPublicacion(publicacionId: 'a', meGusta: 8),
      );
      await _pasar();
      expect(control.publicacion!.meGusta, 8);
      expect(control.publicacion!.meGustaMio, isFalse);
    });

    test('un comentario cambia el número de comentarios', () async {
      publicaciones.emitir(
        const CambioPublicacion(publicacionId: 'a', comentarios: 6),
      );
      await _pasar();
      expect(control.publicacion!.comentarios, 6);
    });

    test('ignora los cambios de otras publicaciones', () async {
      publicaciones.emitir(
        const CambioPublicacion(
          publicacionId: 'b',
          meGusta: 40,
          comentarios: 9,
        ),
      );
      await _pasar();
      expect(control.publicacion!.meGusta, 5);
      expect(control.publicacion!.comentarios, 2);
    });

    test('mientras un me gusta mío está en camino ignora los cambios del '
        'total', () async {
      final espera = publicaciones.esperaMeGusta = Completer<void>();
      final futuro = control.alternarMeGusta();
      publicaciones.emitir(
        const CambioPublicacion(publicacionId: 'a', meGusta: 99),
      );
      await _pasar();
      expect(control.publicacion!.meGusta, 6);
      espera.complete();
      await futuro;
      expect(control.publicacion!.meGusta, 6);
    });

    test('al reconectar vuelve a pedir la publicación', () async {
      publicaciones.lista[0] = publicaciones.lista[0].copyWith(
        meGusta: 11,
        comentarios: 8,
      );
      publicaciones.reconectar();
      await _pasar();
      await _pasar();
      expect(control.publicacion!.meGusta, 11);
      expect(control.publicacion!.comentarios, 8);
    });
  });

  group('ComentariosController con tiempo real', () {
    late ComentariosFalsos comentarios;
    late ComentariosController control;

    EventoComentario nuevo(
      String id, {
      String publicacionId = 'p1',
      String texto = 'de otra persona',
      int total = 3,
    }) => ComentarioNuevoRemoto(
      publicacionId,
      total,
      comentarioDe(id, publicacionId: publicacionId, texto: texto),
    );

    setUp(() {
      comentarios = ComentariosFalsos(
        comentarios: [comentarioDe('c0'), comentarioDe('c1')],
      );
      control = ComentariosController(comentarios, 'p1');
    });
    tearDown(() => control.dispose());

    test('un comentario nuevo de otra persona aparece al final', () async {
      comentarios.emitir(nuevo('r1'));
      await _pasar();
      expect(control.alFinal.map((c) => c.id), ['r1']);
      comentarios.emitir(nuevo('r2'));
      await _pasar();
      expect(control.alFinal.map((c) => c.id), ['r1', 'r2']);
    });

    test('un evento repetido no duplica el comentario', () async {
      comentarios.emitir(nuevo('r1'));
      comentarios.emitir(nuevo('r1'));
      await _pasar();
      expect(control.alFinal, hasLength(1));
    });

    test('ignora los comentarios de otra publicación', () async {
      comentarios.emitir(nuevo('r1', publicacionId: 'p2'));
      await _pasar();
      expect(control.alFinal, isEmpty);
    });

    test('un comentario que una página ya trajo no se agrega', () async {
      await control.pagina(null);
      comentarios.emitir(nuevo('c1'));
      await _pasar();
      expect(control.alFinal, isEmpty);
    });

    test('cuando una página trae el comentario recibido, deja de salir al '
        'final', () async {
      comentarios.emitir(nuevo('r1'));
      await _pasar();
      comentarios.lista.add(comentarioDe('r1'));
      await control.pagina(null);
      expect(control.alFinal, isEmpty);
    });

    test('mi propio comentario se muestra una vez aunque su evento llegue '
        'antes que la respuesta', () async {
      final espera = comentarios.espera = Completer<void>();
      final envio = control.enviar('[prueba] hola');
      comentarios.emitir(nuevo('nuevo-1', texto: '[prueba] hola'));
      await _pasar();
      expect(control.alFinal, hasLength(1));
      espera.complete();
      expect(await envio, isTrue);
      expect(control.alFinal.map((c) => c.id), ['nuevo-1']);
    });

    test('mi propio comentario se muestra una vez aunque su evento llegue '
        'después de la respuesta', () async {
      expect(await control.enviar('[prueba] hola'), isTrue);
      comentarios.emitir(nuevo('nuevo-1', texto: '[prueba] hola'));
      await _pasar();
      expect(control.alFinal.map((c) => c.id), ['nuevo-1']);
    });

    test('un comentario eliminado deja de mostrarse', () async {
      comentarios.emitir(nuevo('r1'));
      await _pasar();
      comentarios.emitir(ComentarioEliminadoRemoto('p1', 2, 'r1'));
      await _pasar();
      expect(control.alFinal, isEmpty);
      expect(control.eliminado(comentarioDe('r1')), isTrue);

      // También uno que ya estaba en una página.
      await control.pagina(null);
      comentarios.emitir(ComentarioEliminadoRemoto('p1', 1, 'c0'));
      await _pasar();
      expect(control.eliminado(comentarioDe('c0')), isTrue);
      expect(control.eliminado(comentarioDe('c1')), isFalse);
    });

    test('un comentario eliminado no vuelve aunque su evento nuevo llegue '
        'después', () async {
      comentarios.emitir(ComentarioEliminadoRemoto('p1', 1, 'r1'));
      comentarios.emitir(nuevo('r1'));
      await _pasar();
      expect(control.alFinal, isEmpty);
    });

    test('sinComentarios espera a la primera página y descuenta los '
        'eliminados', () async {
      expect(control.sinComentarios, isFalse, reason: 'Aún no llega la página');
      await control.pagina(null);
      expect(control.sinComentarios, isFalse);
      comentarios.emitir(const ComentarioEliminadoRemoto('p1', 1, 'c0'));
      await _pasar();
      expect(control.sinComentarios, isFalse);
      comentarios.emitir(const ComentarioEliminadoRemoto('p1', 0, 'c1'));
      await _pasar();
      expect(control.sinComentarios, isTrue);
      comentarios.emitir(nuevo('r1'));
      await _pasar();
      expect(control.sinComentarios, isFalse);
    });

    test('sinComentarios con una primera página vacía', () async {
      comentarios.lista.clear();
      expect(control.primeraVacia, isFalse);
      await control.pagina(null);
      expect(control.sinComentarios, isTrue);
      expect(control.primeraVacia, isTrue);
    });

    test('al reconectar descarta lo recibido y recarga desde la primera '
        'página', () async {
      comentarios.emitir(nuevo('r1'));
      comentarios.emitir(ComentarioEliminadoRemoto('p1', 1, 'c0'));
      await _pasar();
      var avisos = 0;
      control.addListener(() => avisos++);
      comentarios.reconectar();
      await _pasar();
      expect(control.alFinal, isEmpty);
      expect(control.eliminado(comentarioDe('c0')), isFalse);
      expect(avisos, 1);
    });
  });
}
