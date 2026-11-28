/// Una página de una lista paginada por cursor, con la forma de respuesta
/// que usan todas las listas del backend.
class Pagina<T> {
  const Pagina({
    required this.elementos,
    this.siguienteCursor,
    this.hayMas = false,
  });

  final List<T> elementos;

  /// Texto opaco: se guarda y se devuelve tal cual, sin interpretarlo.
  final String? siguienteCursor;
  final bool hayMas;

  /// Lanza [FormatException] si la respuesta no tiene la forma esperada.
  factory Pagina.deJson(Object? json, T Function(Object?) leer) {
    if (json is! Map<String, dynamic>) {
      throw const FormatException('La página no es un objeto');
    }
    final elementos = json['elementos'];
    if (elementos is! List) {
      throw const FormatException('La página no trae elementos');
    }
    final cursor = json['siguienteCursor'];
    return Pagina(
      elementos: [for (final e in elementos) leer(e)],
      siguienteCursor: cursor is String ? cursor : null,
      hayMas: json['hayMas'] == true,
    );
  }
}
