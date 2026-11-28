import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/resultado_filtro.dart';
import 'package:upsglam_movil/paginas/editar/editar_controller.dart';

import '../repositorios_falsos.dart';

void main() {
  late ProcesamientosFalsos procesamientos;
  late EditarController editar;

  setUp(() {
    procesamientos = ProcesamientosFalsos();
    editar = EditarController(procesamientos, const Foto(ruta: 'foto.webp'));
  });

  tearDown(() => editar.dispose());

  test('empieza en Original con la foto sin procesar', () {
    expect(editar.elegido, Filtro.original);
    expect(editar.foto.ruta, 'foto.webp');
    expect(editar.resultado, isNull);
    expect(editar.aplicando, isNull);
    expect(procesamientos.aplicados, isEmpty);
  });

  group('aplicar un filtro', () {
    test(
      'envía la foto original con el filtro y muestra el resultado',
      () async {
        final resultado = await editar.elegirFiltro(Filtro.ups);
        expect(resultado, ResultadoFiltro.aplicado);
        expect(procesamientos.aplicados, [
          (ruta: 'foto.webp', filtro: Filtro.ups),
        ]);
        expect(editar.elegido, Filtro.ups);
        expect(editar.aplicando, isNull);
        expect(editar.resultado!.resultadoClave, 'resultados/yo-id/n1.jpg');
        // La foto que se publica es el resultado y recuerda su procesamiento.
        expect(editar.foto.ruta, 'http://servidor/r/n1.jpg?firma=1');
        expect(editar.foto.filtro, Filtro.ups);
        expect(editar.foto.procesamientoId, 'n1');
        expect(editar.rutaOriginal, 'foto.webp');
      },
    );

    test('mientras espera, la rueda queda marcada y aplicando', () async {
      procesamientos.espera = Completer<void>();
      final futuro = editar.elegirFiltro(Filtro.media);
      await Future<void>.delayed(Duration.zero);
      expect(editar.aplicando, Filtro.media);
      expect(editar.elegido, Filtro.media);
      expect(editar.foto.ruta, 'foto.webp');
      procesamientos.espera!.complete();
      await futuro;
      expect(editar.aplicando, isNull);
    });

    test('un doble toque envía una sola solicitud', () async {
      procesamientos.espera = Completer<void>();
      final primero = editar.elegirFiltro(Filtro.ups);
      final segundo = editar.elegirFiltro(Filtro.ups);
      expect(await segundo, isNull);
      procesamientos.espera!.complete();
      expect(await primero, ResultadoFiltro.aplicado);
      expect(procesamientos.aplicados, hasLength(1));
    });

    test('otro filtro mientras uno se aplica no envía nada', () async {
      procesamientos.espera = Completer<void>();
      final primero = editar.elegirFiltro(Filtro.ups);
      expect(await editar.elegirFiltro(Filtro.sobel), isNull);
      procesamientos.espera!.complete();
      await primero;
      expect(procesamientos.aplicados.map((a) => a.filtro), [Filtro.ups]);
      expect(editar.elegido, Filtro.ups);
    });

    test('tocar el filtro ya aplicado no lo pide otra vez', () async {
      await editar.elegirFiltro(Filtro.ups);
      expect(await editar.elegirFiltro(Filtro.ups), isNull);
      expect(procesamientos.aplicados, hasLength(1));
    });

    test('cambiar de filtro pide el nuevo con la foto original', () async {
      await editar.elegirFiltro(Filtro.ups);
      await editar.elegirFiltro(Filtro.nitidez);
      expect(procesamientos.aplicados, [
        (ruta: 'foto.webp', filtro: Filtro.ups),
        (ruta: 'foto.webp', filtro: Filtro.nitidez),
      ]);
      expect(editar.foto.procesamientoId, 'n2');
      expect(editar.foto.filtro, Filtro.nitidez);
    });

    test('Original vuelve a la foto sin enviar nada', () async {
      await editar.elegirFiltro(Filtro.ups);
      expect(
        await editar.elegirFiltro(Filtro.original),
        ResultadoFiltro.aplicado,
      );
      expect(procesamientos.aplicados, hasLength(1));
      expect(editar.elegido, Filtro.original);
      expect(editar.resultado, isNull);
      expect(editar.foto.ruta, 'foto.webp');
      expect(editar.foto.procesamientoId, isNull);
    });
  });

  group('cuando el servidor responde con error', () {
    final casos = {
      ResultadoFiltro.archivoNoValido: const FalloApi(
        estado: 415,
        codigo: 'formato_no_admitido',
        alerta: TipoAlerta.archivoNoValido,
      ),
      ResultadoFiltro.fotoMuyGrande: const FalloApi(
        estado: 413,
        codigo: 'archivo_muy_grande',
        alerta: TipoAlerta.fotoMuyGrande,
      ),
      ResultadoFiltro.servidorOcupado: const FalloApi(
        estado: 429,
        codigo: 'cola_llena',
        alerta: TipoAlerta.servidorOcupado,
      ),
      ResultadoFiltro.filtrosNoDisponibles: const FalloApi(
        estado: 503,
        codigo: 'gpu_no_disponible',
        alerta: TipoAlerta.filtrosNoDisponibles,
      ),
      ResultadoFiltro.sinConexion: const FalloApi(
        alerta: TipoAlerta.sinConexion,
      ),
      ResultadoFiltro.fotoMuyPequena: const FalloApi(
        estado: 422,
        codigo: 'imagen_muy_pequena',
      ),
      ResultadoFiltro.fallo: const FalloApi(
        estado: 502,
        codigo: 'error_procesamiento',
      ),
    };

    for (final MapEntry(key: esperado, value: fallo) in casos.entries) {
      test('${fallo.estado ?? 'sin respuesta'} es $esperado y vuelve a lo '
          'anterior', () async {
        procesamientos.fallo = fallo;
        expect(await editar.elegirFiltro(Filtro.relieve), esperado);
        expect(editar.aplicando, isNull);
        expect(editar.elegido, Filtro.original);
        expect(editar.resultado, isNull);
        expect(editar.foto.ruta, 'foto.webp');
      });
    }

    test('conserva el filtro anterior ya aplicado', () async {
      await editar.elegirFiltro(Filtro.ups);
      procesamientos.fallo = const FalloApi(estado: 429);
      await editar.elegirFiltro(Filtro.sobel);
      expect(editar.elegido, Filtro.ups);
      expect(editar.foto.procesamientoId, 'n1');
    });

    test('reintentar envía la misma foto y el mismo filtro', () async {
      procesamientos
        ..fallo = const FalloApi(
          estado: 429,
          alerta: TipoAlerta.servidorOcupado,
        )
        ..fallosPendientes = 1;
      expect(
        await editar.elegirFiltro(Filtro.laplaciano),
        ResultadoFiltro.servidorOcupado,
      );
      expect(
        await editar.elegirFiltro(Filtro.laplaciano),
        ResultadoFiltro.aplicado,
      );
      expect(procesamientos.aplicados, [
        (ruta: 'foto.webp', filtro: Filtro.laplaciano),
        (ruta: 'foto.webp', filtro: Filtro.laplaciano),
      ]);
      expect(editar.elegido, Filtro.laplaciano);
      expect(editar.rutaOriginal, 'foto.webp');
    });

    test('un error que no es de la API es un fallo', () async {
      procesamientos.errorInesperado = StateError('x');
      expect(await editar.elegirFiltro(Filtro.ups), ResultadoFiltro.fallo);
      expect(editar.aplicando, isNull);
    });
  });

  test('si la pantalla se cierra mientras espera, no lanza', () async {
    final otro = EditarController(procesamientos, const Foto(ruta: 'x.webp'));
    procesamientos.espera = Completer<void>();
    final futuro = otro.elegirFiltro(Filtro.ups);
    otro.dispose();
    procesamientos.espera!.complete();
    expect(await futuro, ResultadoFiltro.aplicado);
  });
}
