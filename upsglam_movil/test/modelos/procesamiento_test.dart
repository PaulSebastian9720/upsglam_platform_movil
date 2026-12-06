import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/procesamiento.dart';
import 'package:upsglam_movil/modelos/resultado_filtro.dart';
import 'package:upsglam_movil/componentes/app_alerta.dart';

const _lista = {
  'id': 'p-1',
  'filtro': 'media',
  'parametros': {'nivel': 'medio'},
  'estado': 'lista',
  'originalUrl': 'http://servidor/o/p-1.webp?firma=a',
  'originalClave': 'originales/yo/p-1.webp',
  'resultadoUrl': 'http://servidor/r/p-1.jpg?firma=a',
  'resultadoClave': 'resultados/yo/p-1.jpg',
  'creado': '2026-11-28T15:04:05Z',
};

void main() {
  group('Procesamiento.deJson', () {
    test('lee el esquema procesamiento de la regla 08', () {
      final p = Procesamiento.deJson(_lista);
      expect(p.id, 'p-1');
      expect(p.filtro, Filtro.media);
      expect(p.estado, EstadoProcesamiento.lista);
      expect(p.parametros, {'nivel': 'medio'});
      expect(p.original, 'http://servidor/o/p-1.webp?firma=a');
      expect(p.originalClave, 'originales/yo/p-1.webp');
      expect(p.resultado, 'http://servidor/r/p-1.jpg?firma=a');
      expect(p.resultadoClave, 'resultados/yo/p-1.jpg');
      expect(p.creado.toUtc(), DateTime.utc(2026, 11, 28, 15, 4, 5));
      expect(p.error, isNull);
    });

    test('lee publicacionId, que es nulo mientras no se publica', () {
      final sin = Procesamiento.deJson({..._lista, 'publicacionId': null});
      expect(sin.publicacionId, isNull);
      expect(sin.publicado, isFalse);
      final sinCampo = Procesamiento.deJson(_lista);
      expect(sinCampo.publicado, isFalse);
      final con = Procesamiento.deJson({..._lista, 'publicacionId': 'pub-1'});
      expect(con.publicacionId, 'pub-1');
      expect(con.publicado, isTrue);
    });

    test('un filtro fallido trae el código de error y no el resultado', () {
      final p = Procesamiento.deJson({
        ..._lista,
        'estado': 'fallo',
        'resultadoUrl': null,
        'resultadoClave': null,
        'error': 'cola_llena',
      });
      expect(p.estado, EstadoProcesamiento.fallo);
      expect(p.resultado, isNull);
      expect(p.resultadoClave, isNull);
      expect(p.error, 'cola_llena');
    });

    test('un original que no llegó al servidor queda nulo', () {
      final p = Procesamiento.deJson({
        ..._lista,
        'estado': 'fallo',
        'originalUrl': null,
        'originalClave': null,
        'resultadoUrl': null,
        'resultadoClave': null,
      });
      expect(p.original, isNull);
      expect(p.originalClave, isNull);
    });

    test('un filtro sin parámetros deja el mapa vacío', () {
      final p = Procesamiento.deJson({
        ..._lista,
        'filtro': 'ups',
        'parametros': <String, Object?>{},
      });
      expect(p.filtro, Filtro.ups);
      expect(p.parametros, isEmpty);
    });

    test(
      'un procesamiento de antes con filtro sobel (retirado) se lee igual',
      () {
        final p = Procesamiento.deJson({
          ..._lista,
          'filtro': 'sobel',
          'parametros': {'direccion': 'ambas'},
        });
        expect(p.filtro, Filtro.sobel);
        expect(p.parametros, {'direccion': 'ambas'});
      },
    );

    test('rechaza lo que no tiene la forma esperada', () {
      expect(() => Procesamiento.deJson('x'), throwsFormatException);
      expect(
        () => Procesamiento.deJson({..._lista, 'id': null}),
        throwsFormatException,
      );
      expect(
        () => Procesamiento.deJson({..._lista, 'filtro': 'sepia'}),
        throwsFormatException,
      );
      expect(
        () => Procesamiento.deJson({..._lista, 'estado': 'pausa'}),
        throwsFormatException,
      );
      expect(
        () => Procesamiento.deJson({..._lista, 'creado': 'ayer'}),
        throwsFormatException,
      );
    });
  });

  group('Filtro', () {
    test('cada filtro del servidor tiene su código y se reconoce', () {
      for (final f in Filtro.values.where((f) => f != Filtro.original)) {
        expect(Filtro.desdeCodigo(f.codigo!), f);
      }
      expect(Filtro.ups.codigo, 'ups');
      expect(Filtro.laplaciano.codigo, 'laplaciano');
    });

    test('Original no es un filtro del servidor', () {
      expect(Filtro.original.codigo, isNull);
      expect(Filtro.desdeCodigo('original'), isNull);
      expect(Filtro.desdeCodigo('normal'), isNull);
    });
  });

  group('ResultadoFiltro.deFallo', () {
    test('decide por el código HTTP y el código, nunca por el texto', () {
      ResultadoFiltro de(FalloApi f) => ResultadoFiltro.deFallo(f);
      expect(
        de(const FalloApi(alerta: TipoAlerta.sinConexion)),
        ResultadoFiltro.sinConexion,
      );
      expect(
        de(const FalloApi(estado: 415, alerta: TipoAlerta.archivoNoValido)),
        ResultadoFiltro.archivoNoValido,
      );
      expect(
        de(const FalloApi(estado: 413, alerta: TipoAlerta.fotoMuyGrande)),
        ResultadoFiltro.fotoMuyGrande,
      );
      expect(
        de(const FalloApi(estado: 429, alerta: TipoAlerta.servidorOcupado)),
        ResultadoFiltro.servidorOcupado,
      );
      expect(
        de(
          const FalloApi(estado: 503, alerta: TipoAlerta.filtrosNoDisponibles),
        ),
        ResultadoFiltro.filtrosNoDisponibles,
      );
      expect(
        de(const FalloApi(estado: 422, codigo: 'imagen_muy_pequena')),
        ResultadoFiltro.fotoMuyPequena,
      );
      expect(
        de(const FalloApi(estado: 502, codigo: 'error_procesamiento')),
        ResultadoFiltro.fallo,
      );
      expect(de(const FalloApi(estado: 504)), ResultadoFiltro.fallo);
    });
  });
}
