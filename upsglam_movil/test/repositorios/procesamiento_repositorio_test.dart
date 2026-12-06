import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/fallo_guardado.dart';
import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/nivel_filtro.dart';
import 'package:upsglam_movil/modelos/procesamiento.dart';
import 'package:upsglam_movil/repositorios/procesamiento_repositorio.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';
import 'package:upsglam_movil/servicios/descarga_service.dart';
import 'package:upsglam_movil/servicios/galeria_service.dart';

import '../servicios/sesion_service_falso.dart';

Map<String, Object?> _json(String id, {String estado = 'lista'}) => {
  'id': id,
  'filtro': 'ups',
  'parametros': <String, Object?>{},
  'estado': estado,
  'originalUrl': 'http://servidor/o/$id.webp?firma=a',
  'originalClave': 'originales/yo/$id.webp',
  'resultadoUrl': estado == 'lista'
      ? 'http://servidor/r/$id.jpg?firma=a'
      : null,
  'resultadoClave': estado == 'lista' ? 'resultados/yo/$id.jpg' : null,
  'creado': '2026-11-28T15:04:05Z',
};

http.Response _resp(int estado, Object cuerpo) => http.Response(
  jsonEncode(cuerpo),
  estado,
  headers: {'content-type': 'application/json'},
);

class _Galeria implements GaleriaService {
  final guardadas = <String>[];
  final contenidos = <String>[];
  Object? fallo;

  @override
  Future<String?> elegir() async => null;

  @override
  Future<void> guardar(String ruta) async {
    guardadas.add(ruta);
    contenidos.add(File(ruta).readAsStringSync());
    if (fallo != null) throw fallo!;
  }
}

void main() {
  late SesionServiceFalso sesion;
  late List<http.Request> pedidas;
  late http.Response Function(http.Request) responder;
  late _Galeria galeria;
  late Directory carpeta;
  late File foto;
  late ProcesamientoRepositorio repositorio;

  setUp(() {
    sesion = SesionServiceFalso();
    pedidas = [];
    galeria = _Galeria();
    responder = (_) => _resp(201, _json('p-1'));
    carpeta = Directory.systemTemp.createTempSync('procesamiento_prueba');
    foto = File('${carpeta.path}/foto_lista.webp')
      ..writeAsBytesSync(utf8.encode('RIFFxxxxWEBPcontenido'));
    final cliente = MockClient((peticion) async {
      pedidas.add(peticion);
      return responder(peticion);
    });
    repositorio = ProcesamientoRepositorio(
      ApiService(sesion, urlBase: 'http://servidor/api', cliente: cliente),
      DescargaService(cliente: cliente),
      galeria,
    );
  });
  tearDown(() => carpeta.deleteSync(recursive: true));

  Future<FalloApi> falla(Future<Object?> Function() llamada) async {
    try {
      await llamada();
    } on FalloApi catch (e) {
      return e;
    }
    fail('Debía lanzar FalloApi');
  }

  group('aplicar', () {
    test('envía imagen y filtro a POST /procesamientos y lee el 201', () async {
      final p = await repositorio.aplicar(ruta: foto.path, filtro: Filtro.ups);
      final pedida = pedidas.single;
      expect(pedida.method, 'POST');
      expect(pedida.url.path, '/api/procesamientos');
      expect(pedida.headers['Authorization'], 'Bearer token-1');
      expect(pedida.headers['content-type'], startsWith('multipart/form-data'));
      expect(pedida.body, contains('name="imagen"'));
      expect(pedida.body, contains('filename="foto_lista.webp"'));
      expect(pedida.body, contains('contenido'));
      expect(pedida.body, contains('name="filtro"'));
      expect(pedida.body, contains('\r\n\r\nups\r\n'));
      expect(p.id, 'p-1');
      expect(p.filtro, Filtro.ups);
      expect(p.estado, EstadoProcesamiento.lista);
      expect(p.resultado, 'http://servidor/r/p-1.jpg?firma=a');
      expect(p.resultadoClave, 'resultados/yo/p-1.jpg');
    });

    test('no envía parámetros: el servidor usa los de por defecto', () async {
      await repositorio.aplicar(ruta: foto.path, filtro: Filtro.media);
      final cuerpo = pedidas.single.body;
      expect(cuerpo, contains('\r\n\r\nmedia\r\n'));
      expect(cuerpo, isNot(contains('name="nivel"')));
      expect(cuerpo, isNot(contains('name="intensidad"')));
      expect(cuerpo, isNot(contains('name="variante"')));
    });

    test('Original no es un filtro del servidor y no se envía', () async {
      expect(
        () => repositorio.aplicar(ruta: foto.path, filtro: Filtro.original),
        throwsArgumentError,
      );
      expect(pedidas, isEmpty);
    });

    test('ante un 401 renueva y vuelve a subir la foto completa', () async {
      var llamadas = 0;
      responder = (_) => ++llamadas == 1
          ? _resp(401, {'codigo': 'no_autenticado'})
          : _resp(201, _json('p-1'));
      await repositorio.aplicar(ruta: foto.path, filtro: Filtro.cromatica);
      expect(pedidas, hasLength(2));
      expect(pedidas.last.headers['Authorization'], 'Bearer token-2');
      expect(pedidas.last.body, contains('contenido'));
      expect(pedidas.last.body, contains('\r\n\r\ncromatica\r\n'));
    });

    test(
      '415, 413, 429 y 503 llegan como las alertas de la regla 05',
      () async {
        final casos = {
          415: ('formato_no_admitido', (FalloApi e) => e.archivoNoValido),
          413: ('archivo_muy_grande', (FalloApi e) => e.fotoMuyGrande),
          429: ('cola_llena', (FalloApi e) => e.servidorOcupado),
          503: ('gpu_no_disponible', (FalloApi e) => e.filtrosNoDisponibles),
        };
        for (final MapEntry(key: estado, value: (codigo, es))
            in casos.entries) {
          responder = (_) =>
              _resp(estado, {'codigo': codigo, 'procesamientoId': 'x'});
          final e = await falla(
            () => repositorio.aplicar(ruta: foto.path, filtro: Filtro.ups),
          );
          expect(e.estado, estado);
          expect(e.codigo, codigo);
          expect(es(e), isTrue, reason: 'alerta del $estado');
        }
      },
    );

    test('422 con campo y 502 llegan sin alerta', () async {
      responder = (_) =>
          _resp(422, {'codigo': 'parametro_invalido', 'campo': 'filtro'});
      final e422 = await falla(
        () => repositorio.aplicar(ruta: foto.path, filtro: Filtro.ups),
      );
      expect(e422.campo, 'filtro');
      expect(e422.alerta, isNull);
      responder = (_) => _resp(502, {'codigo': 'error_procesamiento'});
      final e502 = await falla(
        () => repositorio.aplicar(ruta: foto.path, filtro: Filtro.ups),
      );
      expect(e502.estado, 502);
      expect(e502.alerta, isNull);
    });

    test('sin conexión llega como la alerta sinConexion', () async {
      final cliente = MockClient((_) async => throw const SocketException('x'));
      final sin = ProcesamientoRepositorio(
        ApiService(sesion, urlBase: 'http://servidor/api', cliente: cliente),
        DescargaService(cliente: cliente),
        galeria,
      );
      final e = await falla(
        () => sin.aplicar(ruta: foto.path, filtro: Filtro.ups),
      );
      expect(e.sinConexion, isTrue);
    });

    test('avisa a quien escucha, también cuando el intento falla', () async {
      var avisos = 0;
      repositorio.cambios.addListener(() => avisos++);
      await repositorio.aplicar(ruta: foto.path, filtro: Filtro.ups);
      expect(avisos, 1);
      responder = (_) => _resp(429, {'codigo': 'cola_llena'});
      await falla(
        () => repositorio.aplicar(ruta: foto.path, filtro: Filtro.ups),
      );
      expect(avisos, 2);
    });

    test('una respuesta que no es un procesamiento es un error', () async {
      responder = (_) => _resp(201, {'x': 1});
      expect(
        () => repositorio.aplicar(ruta: foto.path, filtro: Filtro.ups),
        throwsFormatException,
      );
    });
  });

  group('aplicar sobre el original de otro procesamiento', () {
    test('envía originalDe y el filtro, y no la imagen', () async {
      responder = (_) => _resp(201, _json('p-2'));
      final p = await repositorio.aplicar(
        originalDe: 'p-1',
        filtro: Filtro.nitidez,
      );
      final pedida = pedidas.single;
      expect(pedida.method, 'POST');
      expect(pedida.url.path, '/api/procesamientos');
      expect(pedida.headers['Authorization'], 'Bearer token-1');
      expect(pedida.headers['content-type'], startsWith('multipart/form-data'));
      expect(pedida.body, contains('name="originalDe"'));
      expect(pedida.body, contains('\r\n\r\np-1\r\n'));
      expect(pedida.body, contains('name="filtro"'));
      expect(pedida.body, contains('\r\n\r\nnitidez\r\n'));
      expect(pedida.body, isNot(contains('name="imagen"')));
      expect(pedida.body, isNot(contains('filename=')));
      expect(p.id, 'p-2');
    });

    test('con una imagen no envía originalDe', () async {
      await repositorio.aplicar(ruta: foto.path, filtro: Filtro.ups);
      expect(pedidas.single.body, isNot(contains('originalDe')));
    });

    test('200 con un procesamiento existente es un éxito', () async {
      responder = (_) => _resp(200, _json('p-1'));
      final p = await repositorio.aplicar(
        originalDe: 'p-1',
        filtro: Filtro.ups,
      );
      expect(p.id, 'p-1');
      expect(p.estado, EstadoProcesamiento.lista);
      expect(p.resultado, 'http://servidor/r/p-1.jpg?firma=a');
    });

    test('409 procesamiento_en_curso llega como FalloApi', () async {
      responder = (_) => _resp(409, {
        'codigo': 'procesamiento_en_curso',
        'procesamientoId': 'p-3',
      });
      final e = await falla(
        () => repositorio.aplicar(originalDe: 'p-1', filtro: Filtro.ups),
      );
      expect(e.estado, 409);
      expect(e.codigo, 'procesamiento_en_curso');
      expect(e.alerta, isNull);
    });

    test('404 con un origen que no existe llega como FalloApi', () async {
      responder = (_) => _resp(404, {'codigo': 'no_encontrado'});
      final e = await falla(
        () => repositorio.aplicar(originalDe: 'x', filtro: Filtro.ups),
      );
      expect(e.estado, 404);
      expect(e.codigo, 'no_encontrado');
    });

    test('ante un 401 renueva y repite con el mismo origen', () async {
      var llamadas = 0;
      responder = (_) => ++llamadas == 1
          ? _resp(401, {'codigo': 'no_autenticado'})
          : _resp(201, _json('p-2'));
      await repositorio.aplicar(originalDe: 'p-1', filtro: Filtro.cromatica);
      expect(pedidas, hasLength(2));
      expect(pedidas.last.headers['Authorization'], 'Bearer token-2');
      expect(pedidas.last.body, contains('\r\n\r\np-1\r\n'));
      expect(pedidas.last.body, contains('\r\n\r\ncromatica\r\n'));
    });

    test('avisa a quien escucha, también cuando falla', () async {
      var avisos = 0;
      repositorio.cambios.addListener(() => avisos++);
      await repositorio.aplicar(originalDe: 'p-1', filtro: Filtro.ups);
      responder = (_) => _resp(409, {'codigo': 'procesamiento_en_curso'});
      await falla(
        () => repositorio.aplicar(originalDe: 'p-1', filtro: Filtro.ups),
      );
      expect(avisos, 2);
    });

    test('se envía la imagen o el origen, uno solo', () async {
      expect(
        () => repositorio.aplicar(filtro: Filtro.ups),
        throwsArgumentError,
      );
      expect(
        () => repositorio.aplicar(
          ruta: foto.path,
          originalDe: 'p-1',
          filtro: Filtro.ups,
        ),
        throwsArgumentError,
      );
      expect(
        () => repositorio.aplicar(originalDe: 'p-1', filtro: Filtro.original),
        throwsArgumentError,
      );
      expect(pedidas, isEmpty);
    });
  });

  Map<String, Object?> grupoJson() => {
    'originalClave': 'originales/yo/o-1.webp',
    'originalUrl': 'http://servidor/o/o-1.webp?firma=a',
    'creado': '2026-11-28T15:04:05Z',
    'procesamientos': [
      {
        'id': 'p-2',
        'filtro': 'laplaciano',
        'parametros': {'intensidad': 8},
        'estado': 'lista',
        'resultadoUrl': 'http://servidor/r/p-2.jpg?firma=a',
        'resultadoClave': 'resultados/yo/p-2.jpg',
        'publicacionId': 'pub-1',
        'creado': '2026-11-28T15:04:05Z',
      },
      {
        'id': 'p-1',
        'filtro': 'media',
        'parametros': {'nivel': 'medio'},
        'estado': 'fallo',
        'resultadoUrl': null,
        'resultadoClave': null,
        'publicacionId': null,
        'error': 'cola_llena',
        'creado': '2026-11-28T15:00:00Z',
      },
    ],
  };

  group('historial por foto', () {
    test('pide GET /historial/fotos sin cursor la primera vez', () async {
      responder = (_) => _resp(200, {
        'elementos': [grupoJson()],
        'siguienteCursor': 'AbC==',
        'hayMas': true,
      });
      final pagina = await repositorio.historialFotos();
      final p = pedidas.single;
      expect(p.method, 'GET');
      expect(p.url.path, '/api/historial/fotos');
      expect(p.url.queryParameters, isEmpty);
      final foto = pagina.elementos.single;
      expect(foto.originalClave, 'originales/yo/o-1.webp');
      expect(foto.original, 'http://servidor/o/o-1.webp?firma=a');
      expect(foto.procesamientos.map((e) => e.id), ['p-2', 'p-1']);
      // Cada filtro recibe el original de la foto.
      expect(foto.procesamientos.last.original, foto.original);
      expect(foto.procesamientos.last.originalClave, foto.originalClave);
      expect(foto.procesamientos.last.estado, EstadoProcesamiento.fallo);
      expect(foto.procesamientos.first.publicacionId, 'pub-1');
      expect(foto.procesamientos.first.nivel!.nombre, 'Fuerte');
      expect(pagina.siguienteCursor, 'AbC==');
      expect(pagina.hayMas, isTrue);
    });

    test('devuelve el cursor tal cual, sin interpretarlo', () async {
      responder = (_) => _resp(200, {
        'elementos': <Object>[],
        'siguienteCursor': null,
        'hayMas': false,
      });
      final pagina = await repositorio.historialFotos(
        cursor: 'AbC==',
        limite: 10,
      );
      expect(pedidas.single.url.queryParameters, {
        'cursor': 'AbC==',
        'limite': '10',
      });
      expect(pagina.elementos, isEmpty);
      expect(pagina.hayMas, isFalse);
      expect(pagina.siguienteCursor, isNull);
    });

    test('un error del servidor llega como FalloApi', () async {
      responder = (_) => _resp(422, {'codigo': 'campo_invalido'});
      final e = await falla(() => repositorio.historialFotos(cursor: 'mal'));
      expect(e.estado, 422);
    });
  });

  group('foto con ficha técnica', () {
    test('pide GET /procesamientos/{id}/foto y lee las métricas', () async {
      final json = grupoJson();
      (json['procesamientos']! as List)[0] = {
        ...(json['procesamientos']! as List)[0] as Map<String, Object?>,
        'metricas': {
          'gpuSolicitudId': 'e0e028d9aaaa',
          'ancho': 1170,
          'alto': 576,
          'hilosLanzados': 1363968,
          'msKernel': 0.55,
          'msCpuGpu': 0.98,
          'msGpuCpu': 2.99,
          'msTotalServicio': 57.23,
          'msTotalApi': 2451.88,
          'tiemposServicio': {
            'decodificacion': 39.85,
            'cola': 0.14,
            'gpu': 12.99,
            'codificacion': 4.0,
            'total': 57.23,
          },
          'kernels': [
            {
              'orden': 1,
              'kernel': 'convolucion_gris',
              'bloque': [16, 16],
              'grid': [74, 36],
              'hilos': 681984,
              'ms': 0.28,
            },
            {
              'orden': 2,
              'kernel': 'convolucion_gris',
              'bloque': [16, 16],
              'grid': [74, 36],
              'hilos': 681984,
              'ms': 0.27,
            },
          ],
        },
      };
      responder = (_) => _resp(200, json);
      final foto = await repositorio.foto('p-2');
      expect(pedidas.single.method, 'GET');
      expect(pedidas.single.url.path, '/api/procesamientos/p-2/foto');
      final m = foto.procesamientos.first.metricas!;
      expect(m.pixeles, 673920);
      expect(m.hilosSinPixel, 8064);
      expect(m.kernels.map((k) => k.ms), [0.28, 0.27]);
      expect(m.kernels.first.bloque, (16, 16));
      expect(m.kernels.first.bloques, 2664);
      // CPU del filtro: GPU del servicio menos kernels y las dos copias.
      expect(m.msCpuFiltro, closeTo(12.99 - 0.55 - 0.98 - 2.99, 1e-9));
      expect(m.msFueraDelServicio, closeTo(2451.88 - 57.23, 1e-9));
      expect(foto.procesamientos.last.metricas, isNull);
    });

    test('las métricas de un filtro que falló llegan sin cifras', () async {
      final json = grupoJson();
      (json['procesamientos']! as List)[1] = {
        ...(json['procesamientos']! as List)[1] as Map<String, Object?>,
        'metricas': {
          'gpuSolicitudId': null,
          'ancho': null,
          'alto': null,
          'hilosLanzados': null,
          'msKernel': null,
          'msCpuGpu': null,
          'msGpuCpu': null,
          'msTotalServicio': null,
          'msTotalApi': null,
          'tiemposServicio': null,
          'kernels': <Object>[],
        },
      };
      responder = (_) => _resp(200, json);
      final foto = await repositorio.foto('p-1');
      final m = foto.procesamientos.last.metricas!;
      expect(m.hayDatos, isFalse);
      expect(m.hayTiempos, isFalse);
      expect(m.msCpuFiltro, isNull);
      expect(m.pixeles, isNull);
    });

    test('un procesamiento ajeno o inexistente es un 404', () async {
      responder = (_) => _resp(404, {'codigo': 'no_encontrado'});
      final e = await falla(() => repositorio.foto('x'));
      expect(e.estado, 404);
      expect(e.codigo, 'no_encontrado');
    });

    test('una respuesta sin procesamientos no es válida', () async {
      responder = (_) => _resp(200, {...grupoJson(), 'procesamientos': []});
      expect(() => repositorio.foto('p-1'), throwsA(isA<FormatException>()));
    });
  });

  group('procesamiento', () {
    test('pide GET /procesamientos/{id}', () async {
      responder = (_) => _resp(200, _json('p-9'));
      final p = await repositorio.procesamiento('p-9');
      expect(pedidas.single.url.path, '/api/procesamientos/p-9');
      expect(p.id, 'p-9');
    });

    test('un procesamiento ajeno o inexistente es un 404', () async {
      responder = (_) => _resp(404, {'codigo': 'no_encontrado'});
      final e = await falla(() => repositorio.procesamiento('x'));
      expect(e.estado, 404);
      expect(e.codigo, 'no_encontrado');
    });
  });

  group('aplicar con un nivel', () {
    /// El valor de una parte `multipart` del cuerpo, o nulo si no viene.
    String? parte(String cuerpo, String nombre) => RegExp(
      'name="$nombre"\r\n\r\n([^\r]*)\r\n',
    ).firstMatch(cuerpo)?.group(1);

    for (final (filtro, parametro) in [
      (Filtro.nitidez, 'intensidad'),
      (Filtro.relieve, 'intensidad'),
      (Filtro.laplaciano, 'intensidad'),
      (Filtro.media, 'nivel'),
      (Filtro.cromatica, 'variante'),
    ]) {
      test(
        'cada nivel de ${filtro.nombre} envía su valor en $parametro',
        () async {
          final valores = <String?>[];
          for (final nivel in filtro.niveles) {
            pedidas.clear();
            await repositorio.aplicar(
              ruta: foto.path,
              filtro: filtro,
              nivel: nivel,
            );
            final cuerpo = pedidas.single.body;
            expect(parte(cuerpo, 'filtro'), filtro.name);
            expect(parte(cuerpo, parametro), nivel.valor, reason: nivel.nombre);
            // Solo viaja el parámetro de ese filtro.
            for (final otro in ['nivel', 'intensidad', 'variante']) {
              if (otro != parametro) {
                expect(cuerpo, isNot(contains('name="$otro"')));
              }
            }
            valores.add(parte(cuerpo, parametro));
          }
          expect(valores, filtro.niveles.map((n) => n.valor));
        },
      );
    }

    test('los valores de cada filtro son los de la tabla', () async {
      final enviados = <Filtro, List<String?>>{};
      for (final filtro in [
        Filtro.nitidez,
        Filtro.laplaciano,
        Filtro.relieve,
      ]) {
        for (final nivel in filtro.niveles) {
          pedidas.clear();
          await repositorio.aplicar(
            ruta: foto.path,
            filtro: filtro,
            nivel: nivel,
          );
          (enviados[filtro] ??= []).add(
            parte(pedidas.single.body, 'intensidad'),
          );
        }
      }
      expect(enviados[Filtro.nitidez], ['0.25', '0.5', '1', '1.5', '2']);
      expect(enviados[Filtro.relieve], ['0.25', '0.5', '1', '1.5', '2']);
      expect(enviados[Filtro.laplaciano], ['3', '4', '6', '8', '10']);
    });

    test('con originalDe envía el nivel y no la imagen', () async {
      await repositorio.aplicar(
        originalDe: 'p-1',
        filtro: Filtro.laplaciano,
        nivel: Filtro.laplaciano.niveles[3],
      );
      final cuerpo = pedidas.single.body;
      expect(parte(cuerpo, 'originalDe'), 'p-1');
      expect(parte(cuerpo, 'filtro'), 'laplaciano');
      expect(parte(cuerpo, 'intensidad'), '8');
      expect(cuerpo, isNot(contains('name="imagen"')));
    });

    test(
      'UPS no lleva parámetros y un nivel de otro filtro se rechaza',
      () async {
        await repositorio.aplicar(ruta: foto.path, filtro: Filtro.ups);
        expect(pedidas.single.body, isNot(contains('intensidad')));
        pedidas.clear();
        expect(
          () => repositorio.aplicar(
            ruta: foto.path,
            filtro: Filtro.cromatica,
            nivel: Filtro.laplaciano.niveles[0],
          ),
          throwsArgumentError,
        );
        expect(pedidas, isEmpty);
      },
    );

    test('la respuesta con parametros se lee y se reconoce el nivel', () async {
      responder = (_) => _resp(201, {
        ..._json('p-9'),
        'filtro': 'laplaciano',
        'parametros': {'intensidad': 8.0},
      });
      final p = await repositorio.aplicar(
        ruta: foto.path,
        filtro: Filtro.laplaciano,
        nivel: Filtro.laplaciano.niveles[3],
      );
      expect(p.parametros, {'intensidad': 8.0});
      expect(
        NivelFiltro.deParametros(p.filtro, p.parametros)?.nombre,
        'Fuerte',
      );
    });
  });

  group('reintentar', () {
    Procesamiento fallido({String? original = 'http://servidor/o/p-0.webp'}) =>
        Procesamiento(
          id: 'p-0',
          filtro: Filtro.media,
          estado: EstadoProcesamiento.fallo,
          creado: DateTime(2026, 11, 28),
          original: original,
        );

    test('baja el original y lo envía de nuevo con el mismo filtro', () async {
      responder = (p) => p.method == 'GET'
          ? http.Response('FOTO-ORIGINAL', 200)
          : _resp(201, {..._json('p-1'), 'filtro': 'media'});
      final p = await repositorio.reintentar(fallido());
      expect(pedidas, hasLength(2));
      expect(pedidas.first.method, 'GET');
      expect(pedidas.first.url.toString(), 'http://servidor/o/p-0.webp');
      // La dirección firmada ya lleva su permiso: no se envía el token.
      expect(pedidas.first.headers.containsKey('Authorization'), isFalse);
      expect(pedidas.last.method, 'POST');
      expect(pedidas.last.body, contains('FOTO-ORIGINAL'));
      expect(pedidas.last.body, contains('\r\n\r\nmedia\r\n'));
      expect(p.id, 'p-1');
    });

    test('un fallido con nivel se reintenta con el mismo nivel', () async {
      responder = (p) => p.method == 'GET'
          ? http.Response('FOTO-ORIGINAL', 200)
          : _resp(201, {..._json('p-1'), 'filtro': 'laplaciano'});
      await repositorio.reintentar(
        Procesamiento(
          id: 'p-0',
          filtro: Filtro.laplaciano,
          estado: EstadoProcesamiento.fallo,
          creado: DateTime(2026, 11, 28),
          original: 'http://servidor/o/p-0.webp',
          parametros: const {'intensidad': 4},
        ),
      );
      expect(pedidas.last.body, contains('name="intensidad"\r\n\r\n4\r\n'));
    });

    test('sin el original en el servidor no hay qué reintentar', () async {
      expect(
        () => repositorio.reintentar(fallido(original: null)),
        throwsStateError,
      );
      expect(pedidas, isEmpty);
    });

    test('si el servidor responde con error, lo propaga', () async {
      responder = (p) => p.method == 'GET'
          ? http.Response('FOTO', 200)
          : _resp(429, {'codigo': 'cola_llena'});
      final e = await falla(() => repositorio.reintentar(fallido()));
      expect(e.servidorOcupado, isTrue);
    });
  });

  group('guardarResultado', () {
    final lista = Procesamiento(
      id: 'p-1',
      filtro: Filtro.ups,
      estado: EstadoProcesamiento.lista,
      creado: DateTime(2026, 11, 28),
      resultado: 'http://servidor/r/p-1.jpg?firma=a',
    );

    test('baja el resultado y lo guarda como JPG en la galería', () async {
      responder = (_) => http.Response('FOTO-RESULTADO', 200);
      await repositorio.guardarResultado(lista);
      expect(
        pedidas.single.url.toString(),
        'http://servidor/r/p-1.jpg?firma=a',
      );
      expect(galeria.guardadas.single, endsWith('/upsglam_p-1.jpg'));
      expect(galeria.contenidos.single, 'FOTO-RESULTADO');
    });

    test('borra el archivo temporal, también si el guardado falla', () async {
      responder = (_) => http.Response('FOTO-RESULTADO', 200);
      await repositorio.guardarResultado(lista);
      expect(File(galeria.guardadas.single).existsSync(), isFalse);
      galeria.fallo = const FalloGuardado(sinPermiso: true);
      await expectLater(
        repositorio.guardarResultado(lista),
        throwsA(isA<FalloGuardado>()),
      );
      expect(File(galeria.guardadas.last).existsSync(), isFalse);
    });

    test('sin resultado no hay nada que guardar', () async {
      expect(
        () => repositorio.guardarResultado(
          Procesamiento(
            id: 'p-2',
            filtro: Filtro.ups,
            estado: EstadoProcesamiento.fallo,
            creado: DateTime(2026, 11, 28),
          ),
        ),
        throwsStateError,
      );
      expect(pedidas, isEmpty);
    });

    test('si la descarga falla, no se guarda nada', () async {
      responder = (_) => http.Response('', 403);
      final e = await falla(() => repositorio.guardarResultado(lista));
      expect(e.estado, 403);
      expect(galeria.guardadas, isEmpty);
    });
  });
}
