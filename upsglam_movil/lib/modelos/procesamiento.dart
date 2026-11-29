import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/metricas_gpu.dart';
import 'package:upsglam_movil/modelos/nivel_filtro.dart';

enum EstadoProcesamiento {
  aplicando,
  lista,
  fallo;

  static EstadoProcesamiento? desdeTexto(Object? texto) => switch (texto) {
    'aplicando' => aplicando,
    'lista' => lista,
    'fallo' => fallo,
    _ => null,
  };
}

/// Un filtro pedido al servidor, con su foto original y su resultado.
class Procesamiento {
  const Procesamiento({
    required this.id,
    required this.filtro,
    required this.estado,
    required this.creado,
    this.parametros = const {},
    this.original,
    this.originalClave,
    this.resultado,
    this.resultadoClave,
    this.error,
    this.publicacionId,
    this.metricas,
  });

  final String id;
  final Filtro filtro;
  final EstadoProcesamiento estado;
  final DateTime creado;

  /// Valores que el servidor aplicó, incluidos los que tomó por defecto.
  final Map<String, Object?> parametros;

  /// Dirección firmada de la foto original. Es nula si la foto no llegó a
  /// guardarse en el servidor.
  final String? original;

  /// Ruta estable del original en el servidor: no cambia entre consultas, a
  /// diferencia de [original], y sirve de clave de caché.
  final String? originalClave;

  /// Solo existe cuando el estado es lista.
  final String? resultado;

  /// Ruta estable del resultado; clave de caché de [resultado].
  final String? resultadoClave;

  /// Código del motivo cuando el estado es fallo.
  final String? error;

  /// Identificador de la publicación creada con este procesamiento. Es nulo
  /// mientras la foto no se haya publicado, o si la publicación se eliminó.
  final String? publicacionId;

  bool get publicado => publicacionId != null;

  /// Ficha técnica de GPU. Solo la entrega `GET /procesamientos/{id}/foto`.
  final MetricasGpu? metricas;

  /// La variante que se aplicó (Medio, Fuerte...), o nula si el filtro no
  /// tiene niveles o el valor no es uno de ellos.
  NivelFiltro? get nivel => NivelFiltro.deParametros(filtro, parametros);

  /// Copia con el original de la foto, que las listas agrupadas por foto
  /// entregan una sola vez y no en cada procesamiento.
  Procesamiento conOriginal({String? original, String? clave}) => Procesamiento(
    id: id,
    filtro: filtro,
    estado: estado,
    creado: creado,
    parametros: parametros,
    original: original,
    originalClave: clave,
    resultado: resultado,
    resultadoClave: resultadoClave,
    error: error,
    publicacionId: publicacionId,
    metricas: metricas,
  );

  /// Lee el esquema `procesamiento` de la API. Lanza [FormatException] si
  /// falta un dato obligatorio o trae un filtro o un estado desconocidos.
  factory Procesamiento.deJson(Object? datos) {
    if (datos is! Map<String, dynamic>) {
      throw const FormatException('El procesamiento no es un objeto');
    }
    final id = datos['id'];
    final filtro = datos['filtro'];
    final creado = datos['creado'];
    final estado = EstadoProcesamiento.desdeTexto(datos['estado']);
    if (id is! String || filtro is! String || creado is! String) {
      throw const FormatException('El procesamiento está incompleto');
    }
    final conocido = Filtro.desdeCodigo(filtro);
    final fecha = DateTime.tryParse(creado);
    if (conocido == null || estado == null || fecha == null) {
      throw const FormatException('El procesamiento trae datos desconocidos');
    }
    final parametros = datos['parametros'];
    String? texto(String campo) {
      final valor = datos[campo];
      return valor is String ? valor : null;
    }

    return Procesamiento(
      id: id,
      filtro: conocido,
      estado: estado,
      creado: fecha.toLocal(),
      parametros: parametros is Map<String, dynamic> ? parametros : const {},
      original: texto('originalUrl'),
      originalClave: texto('originalClave'),
      resultado: texto('resultadoUrl'),
      resultadoClave: texto('resultadoClave'),
      error: texto('error'),
      publicacionId: texto('publicacionId'),
      metricas: datos['metricas'] == null
          ? null
          : MetricasGpu.deJson(datos['metricas']),
    );
  }
}
