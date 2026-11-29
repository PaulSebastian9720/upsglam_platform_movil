import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/foto_historial.dart';
import 'package:upsglam_movil/modelos/nivel_filtro.dart';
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

  /// Pide al servidor aplicar [filtro] y espera a que termine. La foto se
  /// indica de una de dos formas, nunca de las dos: [ruta] sube la imagen del
  /// teléfono; [originalDe] es el id de un procesamiento propio ya terminado
  /// de esa misma foto, cuyo original el servidor reutiliza sin que la imagen
  /// vuelva a viajar. Si ya existe un procesamiento con ese original, ese
  /// filtro y esos parámetros, el servidor lo devuelve (200) en lugar de crear
  /// otro.
  ///
  /// [nivel] es la variante elegida del filtro; se envía su valor en el
  /// parámetro del filtro (`intensidad`, `nivel` o `direccion`). Sin nivel no
  /// se envía ningún parámetro y el servidor usa los valores por defecto; en
  /// ambos casos los valores aplicados vuelven en `parametros`. Si el servidor
  /// responde con error, el intento queda en el historial como fallido.
  Future<Procesamiento> aplicar({
    String? ruta,
    String? originalDe,
    required Filtro filtro,
    NivelFiltro? nivel,
  }) async {
    final codigo = filtro.codigo;
    if (codigo == null) {
      throw ArgumentError.value(
        filtro,
        'filtro',
        'No es un filtro del servidor',
      );
    }
    if ((ruta == null) == (originalDe == null)) {
      throw ArgumentError(
        'Se envía la foto (ruta) o el procesamiento de origen (originalDe), '
        'uno solo',
      );
    }
    if (nivel != null && nivel.filtro != filtro) {
      throw ArgumentError.value(
        nivel,
        'nivel',
        'No es un nivel de ${filtro.name}',
      );
    }
    final campos = {
      'filtro': codigo,
      if (nivel != null) filtro.parametro!: nivel.valor,
    };
    try {
      return Procesamiento.deJson(
        ruta != null
            ? await _api.subir(
                'POST',
                '/procesamientos',
                campo: 'imagen',
                archivo: ruta,
                campos: campos,
              )
            : await _api.formulario(
                'POST',
                '/procesamientos',
                campos: {...campos, 'originalDe': ?originalDe},
              ),
      );
    } finally {
      // También un intento fallido queda en el historial.
      _cambios.avisar();
    }
  }

  /// Una página del historial agrupado por foto: cada elemento es una foto
  /// con todos sus filtros, de la que tiene el filtro más reciente a la más
  /// antigua. No trae las métricas de GPU.
  Future<Pagina<FotoHistorial>> historialFotos({
    String? cursor,
    int? limite,
  }) async => Pagina.deJson(
    await _api.get(
      '/historial/fotos',
      consulta: {'limite': ?limite?.toString(), 'cursor': ?cursor},
    ),
    FotoHistorial.deJson,
  );

  /// La foto a la que pertenece el procesamiento [id], con todos sus filtros
  /// y la ficha técnica de GPU de cada uno. Son datos privados del
  /// propietario.
  Future<FotoHistorial> foto(String id) async => FotoHistorial.deJson(
    await _api.get('/procesamientos/${Uri.encodeComponent(id)}/foto'),
  );

  Future<Procesamiento> procesamiento(String id) async => Procesamiento.deJson(
    await _api.get('/procesamientos/${Uri.encodeComponent(id)}'),
  );

  /// Vuelve a pedir el mismo filtro, con el mismo nivel, sobre la misma foto
  /// original, que se baja del servidor. Crea un procesamiento nuevo; el
  /// fallido se conserva en el historial.
  Future<Procesamiento> reintentar(Procesamiento procesamiento) async {
    final url = procesamiento.original;
    if (url == null) throw StateError('El original no está en el servidor');
    final ruta = await _descargas.aArchivo(url, extension: 'webp');
    try {
      return await aplicar(
        ruta: ruta,
        filtro: procesamiento.filtro,
        nivel: NivelFiltro.deParametros(
          procesamiento.filtro,
          procesamiento.parametros,
        ),
      );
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
