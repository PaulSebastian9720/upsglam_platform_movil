/// Lo mínimo de un usuario que acompaña a una publicación o a una lista.
class Autor {
  const Autor({required this.id, required this.usuario, this.avatar});

  final String id;
  final String usuario;

  /// Ruta o URL de la foto; nulo si no tiene.
  final String? avatar;

  /// Lee el autor que acompaña a una publicación o a un comentario
  /// (`avatarUrl` es nulo mientras no tenga foto). Lanza [FormatException] si
  /// falta el id o el usuario.
  factory Autor.deJson(Object? datos) {
    if (datos is! Map<String, dynamic>) {
      throw const FormatException('El autor no es un objeto');
    }
    final id = datos['id'];
    final usuario = datos['usuario'];
    if (id is! String || usuario is! String) {
      throw const FormatException('El autor no trae id o usuario');
    }
    final avatar = datos['avatarUrl'];
    return Autor(
      id: id,
      usuario: usuario,
      avatar: avatar is String ? avatar : null,
    );
  }
}
