import 'package:upsglam_movil/modelos/comentario.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';

/// Única fuente de los comentarios. Los errores llegan como `FalloApi`; una
/// publicación que no existe o no es visible responde 404.
class ComentariosRepositorio {
  ComentariosRepositorio(this._api);

  final ApiService _api;

  /// Del más antiguo al más nuevo: el último queda junto al campo de escribir.
  Future<Pagina<Comentario>> dePublicacion(
    String publicacionId, {
    String? cursor,
    int? limite,
  }) async => Pagina.deJson(
    await _api.get(
      _ruta(publicacionId),
      consulta: {'limite': ?limite?.toString(), 'cursor': ?cursor},
    ),
    (datos) => Comentario.deJson(datos, publicacionId: publicacionId),
  );

  /// El texto va sin los espacios de los extremos; admite de 1 a 300
  /// caracteres.
  Future<Comentario> comentar(String publicacionId, String texto) async =>
      Comentario.deJson(
        await _api.post(_ruta(publicacionId), cuerpo: {'texto': texto.trim()}),
        publicacionId: publicacionId,
      );

  /// Lo puede eliminar quien lo escribió o el autor de la publicación.
  Future<void> eliminar(String comentarioId) async {
    await _api.delete('/comentarios/${Uri.encodeComponent(comentarioId)}');
  }

  String _ruta(String publicacionId) =>
      '/publicaciones/${Uri.encodeComponent(publicacionId)}/comentarios';
}
