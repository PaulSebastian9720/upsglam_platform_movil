import 'package:upsglam_movil/modelos/procesamiento.dart';

/// Una foto del historial con todos los filtros que se le aplicaron, del más
/// nuevo al más antiguo (`GET /historial/fotos`). La foto se identifica por
/// [originalClave], la ruta del original en el servidor.
class FotoHistorial {
  const FotoHistorial({
    required this.originalClave,
    required this.creado,
    required this.procesamientos,
    this.original,
  });

  final String originalClave;

  /// Dirección firmada del original; nula si no llegó a guardarse.
  final String? original;

  /// Fecha del procesamiento más reciente.
  final DateTime creado;

  /// Nunca está vacía.
  final List<Procesamiento> procesamientos;

  /// Lee una foto con sus procesamientos. Cada procesamiento recibe el
  /// original de la foto, que la API no repite en ellos. Lanza
  /// [FormatException] si falta un dato obligatorio.
  factory FotoHistorial.deJson(Object? datos) {
    if (datos is! Map<String, dynamic>) {
      throw const FormatException('La foto no es un objeto');
    }
    final clave = datos['originalClave'];
    final url = datos['originalUrl'];
    final creado = datos['creado'];
    final lista = datos['procesamientos'];
    if (clave is! String || creado is! String || lista is! List) {
      throw const FormatException('La foto está incompleta');
    }
    final fecha = DateTime.tryParse(creado);
    if (fecha == null || lista.isEmpty) {
      throw const FormatException('La foto trae datos inválidos');
    }
    final original = url is String ? url : null;
    return FotoHistorial(
      originalClave: clave,
      original: original,
      creado: fecha.toLocal(),
      procesamientos: [
        for (final p in lista)
          Procesamiento.deJson(p).conOriginal(original: original, clave: clave),
      ],
    );
  }
}
