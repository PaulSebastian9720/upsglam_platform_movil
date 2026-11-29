import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/fallo_guardado.dart';
import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/procesamiento.dart';
import 'package:upsglam_movil/modelos/resultado_filtro.dart';
import 'package:upsglam_movil/paginas/historial_detalle/historial_detalle_controller.dart';
import 'package:upsglam_movil/paginas/perfil/historial_controller.dart';

import '../repositorios_falsos.dart';

void main() {
  late ProcesamientosFalsos procesamientos;

  setUp(() => procesamientos = ProcesamientosFalsos());

  group('HistorialController', () {
    test('pide cada página con su cursor, sin interpretarlo', () async {
      procesamientos.historialLista.addAll([
        for (var i = 0; i < 20; i++) procesamientoLista('h$i'),
      ]);
      final historial = HistorialController(procesamientos);
      final primera = await historial.pagina(null);
      expect(primera.elementos, hasLength(10));
      expect(primera.hayMas, isTrue);
      final segunda = await historial.pagina(primera.siguienteCursor);
      expect(segunda.elementos, hasLength(10));
      expect(segunda.hayMas, isFalse);
      expect(procesamientos.paginas, [null, '10']);
      historial.dispose();
    });

    test('agrupa por foto: un elemento con todos sus filtros', () async {
      procesamientos.historialLista.addAll([
        procesamientoLista('c', originalClave: 'o/1'),
        procesamientoLista('b', originalClave: 'o/2'),
        procesamientoLista('a', originalClave: 'o/1'),
      ]);
      final historial = HistorialController(procesamientos);
      final pagina = await historial.pagina(null);
      expect(pagina.elementos.map((f) => f.originalClave), ['o/1', 'o/2']);
      expect(pagina.elementos.first.procesamientos.map((p) => p.id), [
        'c',
        'a',
      ]);
      historial.dispose();
    });

    test('un error de la API llega a quien pide la página', () async {
      procesamientos.fallo = const FalloApi(estado: 500);
      final historial = HistorialController(procesamientos);
      await expectLater(historial.pagina(null), throwsA(isA<FalloApi>()));
      historial.dispose();
    });
  });

  group('HistorialDetalleController', () {
    Future<HistorialDetalleController> abrir(Procesamiento p) async {
      procesamientos.historialLista.add(p);
      final detalle = HistorialDetalleController(procesamientos, p.id);
      await Future<void>.delayed(Duration.zero);
      return detalle;
    }

    test('carga la foto con todos sus filtros por el id de uno', () async {
      procesamientos.historialLista.addAll([
        procesamientoLista('b', originalClave: 'o/1', filtro: Filtro.media),
        procesamientoLista('c', originalClave: 'o/2'),
      ]);
      final detalle = await abrir(
        procesamientoLista('a', originalClave: 'o/1'),
      );
      expect(procesamientos.fotosPedidas, ['a']);
      expect(detalle.procesamientos.map((p) => p.id), ['b', 'a']);
      // Elige el filtro con el que se abrió.
      expect(detalle.procesamiento!.id, 'a');
      detalle.dispose();
    });

    test('elegir otro filtro no pide nada: ya está en memoria', () async {
      procesamientos.historialLista.addAll([
        procesamientoLista('b', originalClave: 'o/1', filtro: Filtro.media),
        procesamientoLista('a', originalClave: 'o/1'),
      ]);
      final detalle = HistorialDetalleController(procesamientos, 'a');
      await Future<void>.delayed(Duration.zero);
      var avisos = 0;
      detalle.addListener(() => avisos++);
      detalle.seleccionar('b');
      expect(detalle.procesamiento!.id, 'b');
      expect(detalle.procesamiento!.filtro, Filtro.media);
      expect(detalle.foto, 'http://servidor/r/b.jpg?firma=1');
      detalle.seleccionar('a');
      expect(detalle.procesamiento!.id, 'a');
      expect(avisos, 2);
      expect(procesamientos.fotosPedidas, ['a']);
      detalle.dispose();
    });

    test('elegir un filtro deja de ver la original', () async {
      procesamientos.historialLista.addAll([
        procesamientoLista('b', originalClave: 'o/1'),
        procesamientoLista('a', originalClave: 'o/1'),
      ]);
      final detalle = HistorialDetalleController(procesamientos, 'a');
      await Future<void>.delayed(Duration.zero);
      detalle.verOriginal();
      expect(detalle.viendoOriginal, isTrue);
      detalle.seleccionar('b');
      expect(detalle.viendoOriginal, isFalse);
      detalle.dispose();
    });

    test('cargar vuelve a pedir la foto, por ejemplo tras publicar', () async {
      final detalle = await abrir(procesamientoLista('a'));
      expect(detalle.procesamiento!.publicado, isFalse);
      procesamientos.historialLista[0] = procesamientoLista(
        'a',
        publicacionId: 'pub-1',
      );
      await detalle.cargar();
      expect(procesamientos.fotosPedidas, ['a', 'a']);
      expect(detalle.procesamiento!.publicado, isTrue);
      detalle.dispose();
    });

    test('si una recarga falla conserva lo que ya tenía', () async {
      final detalle = await abrir(procesamientoLista('a'));
      procesamientos.fallo = const FalloApi(estado: 500);
      await detalle.cargar();
      expect(detalle.fallo, isFalse);
      expect(detalle.procesamiento!.id, 'a');
      detalle.dispose();
    });

    test('carga el procesamiento por su id', () async {
      final detalle = await abrir(procesamientoLista('a'));
      expect(detalle.procesamiento!.id, 'a');
      expect(detalle.lista, isTrue);
      expect(detalle.foto, 'http://servidor/r/a.jpg?firma=1');
      expect(detalle.claveFoto, 'resultados/yo-id/a.jpg');
      detalle.verOriginal();
      expect(detalle.foto, 'http://servidor/o/a.webp?firma=1');
      expect(detalle.claveFoto, 'originales/yo-id/a.webp');
      detalle.dispose();
    });

    test('si no se puede leer, lo indica y se puede repetir', () async {
      final detalle = HistorialDetalleController(procesamientos, 'no-existe');
      await Future<void>.delayed(Duration.zero);
      expect(detalle.fallo, isTrue);
      procesamientos.historialLista.add(procesamientoLista('no-existe'));
      await detalle.cargar();
      expect(detalle.fallo, isFalse);
      expect(detalle.procesamiento, isNotNull);
      detalle.dispose();
    });

    group('guardar', () {
      test('guarda el resultado una sola vez con un doble toque', () async {
        final detalle = await abrir(procesamientoLista('a'));
        procesamientos.espera = Completer<void>();
        final primero = detalle.guardar();
        expect(detalle.guardando, isTrue);
        expect(await detalle.guardar(), isNull);
        procesamientos.espera!.complete();
        expect(await primero, ResultadoGuardar.guardada);
        expect(procesamientos.guardados, ['a']);
        expect(detalle.guardando, isFalse);
        detalle.dispose();
      });

      test(
        'distingue la falta de permiso, de conexión y otros fallos',
        () async {
          final detalle = await abrir(procesamientoLista('a'));
          procesamientos.falloGuardado = const FalloGuardado(sinPermiso: true);
          expect(await detalle.guardar(), ResultadoGuardar.sinPermiso);
          procesamientos.falloGuardado = const FalloGuardado();
          expect(await detalle.guardar(), ResultadoGuardar.fallo);
          procesamientos.falloGuardado = const FalloApi(
            alerta: TipoAlerta.sinConexion,
          );
          expect(await detalle.guardar(), ResultadoGuardar.sinConexion);
          procesamientos.falloGuardado = const FalloApi(estado: 403);
          expect(await detalle.guardar(), ResultadoGuardar.fallo);
          procesamientos.falloGuardado = StateError('x');
          expect(await detalle.guardar(), ResultadoGuardar.fallo);
          detalle.dispose();
        },
      );

      test('sin resultado no hay nada que guardar', () async {
        final detalle = await abrir(procesamientoFallo('f'));
        expect(await detalle.guardar(), isNull);
        expect(procesamientos.guardados, isEmpty);
        detalle.dispose();
      });
    });

    group('reintentar', () {
      test('pide de nuevo el filtro y pasa al procesamiento nuevo', () async {
        final detalle = await abrir(procesamientoFallo('f'));
        expect(detalle.puedeReintentar, isTrue);
        expect(await detalle.reintentar(), ResultadoFiltro.aplicado);
        expect(procesamientos.reintentados, ['f']);
        expect(detalle.procesamiento!.id, 'n1');
        // El grupo se vuelve a pedir: ahora incluye el filtro nuevo y el
        // fallido, que sigue en el historial.
        expect(detalle.procesamientos.map((p) => p.id), ['n1', 'f']);
        expect(detalle.lista, isTrue);
        expect(detalle.puedeReintentar, isFalse);
        detalle.dispose();
      });

      test('un doble toque envía una sola solicitud', () async {
        final detalle = await abrir(procesamientoFallo('f'));
        procesamientos.espera = Completer<void>();
        final primero = detalle.reintentar();
        expect(detalle.reintentando, isTrue);
        expect(await detalle.reintentar(), isNull);
        procesamientos.espera!.complete();
        await primero;
        expect(procesamientos.reintentados, ['f']);
        detalle.dispose();
      });

      test('si el servidor falla, conserva el procesamiento fallido', () async {
        final detalle = await abrir(procesamientoFallo('f'));
        procesamientos.fallo = const FalloApi(
          estado: 429,
          alerta: TipoAlerta.servidorOcupado,
        );
        expect(await detalle.reintentar(), ResultadoFiltro.servidorOcupado);
        expect(detalle.procesamiento!.id, 'f');
        expect(detalle.reintentando, isFalse);
        detalle.dispose();
      });

      test('no se reintenta lo que salió bien ni sin original', () async {
        final lista = await abrir(procesamientoLista('a'));
        expect(await lista.reintentar(), isNull);
        lista.dispose();
        final sinOriginal = await abrir(
          Procesamiento(
            id: 'g',
            filtro: Filtro.media,
            estado: EstadoProcesamiento.fallo,
            creado: DateTime(2026, 11, 28),
          ),
        );
        expect(sinOriginal.puedeReintentar, isFalse);
        expect(await sinOriginal.reintentar(), isNull);
        expect(procesamientos.reintentados, isEmpty);
        sinOriginal.dispose();
      });
    });
  });
}
