/// Respuesta del servidor al dar o quitar un me gusta: el total de la
/// publicación ya contando el cambio y si el me gusta es mío.
class EstadoMeGusta {
  const EstadoMeGusta({
    required this.publicacionId,
    required this.meGusta,
    required this.meGustaMio,
  });

  final String publicacionId;
  final int meGusta;
  final bool meGustaMio;

  /// Lanza [FormatException] si falta un dato obligatorio.
  factory EstadoMeGusta.deJson(Object? datos) {
    if (datos is! Map<String, dynamic>) {
      throw const FormatException('El me gusta no es un objeto');
    }
    final id = datos['publicacionId'];
    final total = datos['meGusta'];
    final mio = datos['meGustaMio'];
    if (id is! String || total is! int || mio is! bool) {
      throw const FormatException('El me gusta está incompleto');
    }
    return EstadoMeGusta(publicacionId: id, meGusta: total, meGustaMio: mio);
  }
}
