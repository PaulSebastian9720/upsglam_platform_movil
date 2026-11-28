import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/modelos/procesamiento.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';
import 'package:upsglam_movil/servicios/descarga_service.dart';
import 'package:upsglam_movil/servicios/galeria_service.dart';

/// Única fuente del procesamiento de fotos y de su historial. Los errores
/// llegan como `FalloApi` y los del guardado, como `FalloGuardado`.
class ProcesamientoRepositorio {
  ProcesamientoRepositorio(this._api, this._descargas, this._galeria);

  final ApiService _api;
  final DescargaService _descargas;
  final GaleriaService _galeria;

  /// Avisa cuando se pide un filtro nuevo, para que el historial abierto se
  /// vuelva a pedir.
  Listenable get cambios => _cambios;
  final _cambios = _Aviso();

  /// Pide al servidor aplicar [filtro] a la foto de [ruta] y espera a que
  /// termine. Los parámetros del filtro no se envían: el servidor usa los
  /// valores por defecto y los devuelve en `parametros`. Si el servidor
  /// responde con error, el intento queda en el historial como fallido.
  Future<Procesamiento> aplicar({
    required String ruta,
    required Filtro filtro,
  }) async {
    final codigo = filtro.codigo;
    if (codigo == null) {
      throw ArgumentError.value(
        filtro,
        'filtro',
        'No es un filtro del servidor',
      );
    }
    try {
      return Procesamiento.deJson(
        await _api.subir(
          'POST',
          '/procesamientos',
          campo: 'imagen',
          archivo: ruta,
          campos: {'filtro': codigo},
        ),
      );
    } finally {
      // También un intento fallido queda en el historial.
      _cambios.avisar();
    }
  }

  /// Una página del historial, del más nuevo al más antiguo, con cualquier
  /// estado.
  Future<Pagina<Procesamiento>> historial({
    String? cursor,
    int? limite,
  }) async => Pagina.deJson(
    await _api.get(
      '/historial',
      consulta: {'limite': ?limite?.toString(), 'cursor': ?cursor},
    ),
    Procesamiento.deJson,
  );

  Future<Procesamiento> procesamiento(String id) async => Procesamiento.deJson(
    await _api.get('/procesamientos/${Uri.encodeComponent(id)}'),
  );

  /// Vuelve a pedir el mismo filtro con la misma foto original, que se baja
  /// del servidor. Crea un procesamiento nuevo; el fallido se conserva en el
  /// historial.
  Future<Procesamiento> reintentar(Procesamiento procesamiento) async {
    final url = procesamiento.original;
    if (url == null) throw StateError('El original no está en el servidor');
    final ruta = await _descargas.aArchivo(url, extension: 'webp');
    try {
      return await aplicar(ruta: ruta, filtro: procesamiento.filtro);
    } finally {
      await _descargas.borrar(ruta);
    }
  }

  /// Guarda el resultado en la galería del teléfono.
  Future<void> guardarResultado(Procesamiento procesamiento) async {
    final url = procesamiento.resultado;
    if (url == null) throw StateError('El procesamiento no tiene resultado');
    // El nombre distingue las fotos guardadas en la galería.
    final ruta = await _descargas.aArchivo(
      url,
      extension: 'jpg',
      nombre: 'upsglam_${procesamiento.id}',
    );
    try {
      await _galeria.guardar(ruta);
    } finally {
      await _descargas.borrar(ruta);
    }
  }
}

class _Aviso extends ChangeNotifier {
  void avisar() => notifyListeners();
}
