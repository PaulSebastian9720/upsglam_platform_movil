import 'package:upsglam_movil/modelos/autor.dart';

class Comentario {
  const Comentario({
    required this.id,
    required this.publicacionId,
    required this.autor,
    required this.texto,
    required this.creado,
  });

  final String id;
  final String publicacionId;
  final Autor autor;
  final String texto;
  final DateTime creado;

  /// Lee el esquema `comentario` de la API, que no repite la publicación:
  /// quien lo pide la conoce y la pasa en [publicacionId]. Lanza
  /// [FormatException] si falta un dato obligatorio.
  factory Comentario.deJson(Object? datos, {required String publicacionId}) {
    if (datos is! Map<String, dynamic>) {
      throw const FormatException('El comentario no es un objeto');
    }
    final id = datos['id'];
    final texto = datos['texto'];
    final creado = datos['creado'];
    if (id is! String || texto is! String || creado is! String) {
      throw const FormatException('El comentario está incompleto');
    }
    final fecha = DateTime.tryParse(creado);
    if (fecha == null) {
      throw const FormatException('El comentario trae una fecha inválida');
    }
    return Comentario(
      id: id,
      publicacionId: publicacionId,
      autor: Autor.deJson(datos['autor']),
      texto: texto,
      creado: fecha.toLocal(),
    );
  }
}
