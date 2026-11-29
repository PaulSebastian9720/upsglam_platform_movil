import 'package:upsglam_movil/modelos/comentario.dart';
import 'package:upsglam_movil/modelos/evento_tiempo_real.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';
import 'package:upsglam_movil/servicios/eventos_service.dart';

/// Única fuente de los comentarios. Los errores llegan como `FalloApi`; una
/// publicación que no existe o no es visible responde 404.
///
/// Con [eventos], también entrega los comentarios que otras personas escriben
/// o eliminan mientras la hoja está abierta.
class ComentariosRepositorio {
  ComentariosRepositorio(this._api, {EventosService? eventos})
    : _eventos = eventos;

  final ApiService _api;
  final EventosService? _eventos;

  /// Los comentarios nuevos y eliminados en tiempo real, también los de esta
  /// cuenta: quien escribe un comentario recibe además su propio evento.
  Stream<EventoComentario> get eventos =>
      _eventos?.eventos.where((e) => e is EventoComentario).cast() ??
      const Stream.empty();

  /// Avisa cuando se restablece la conexión de tiempo real tras un corte: lo
  /// ocurrido entretanto no se reenvía.
  Stream<void> get reconectado => _eventos?.reconectado ?? const Stream.empty();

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
