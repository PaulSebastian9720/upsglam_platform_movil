import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/cambio_publicacion.dart';
import 'package:upsglam_movil/modelos/estado_me_gusta.dart';
import 'package:upsglam_movil/modelos/evento_tiempo_real.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';
import 'package:upsglam_movil/servicios/eventos_service.dart';

/// Única fuente de las publicaciones. Los errores llegan como `FalloApi`;
/// una publicación que no existe o no es visible responde 404.
///
/// Con [eventos], también entrega los cambios que otras personas hacen en los
/// me gusta y los comentarios mientras la pantalla está abierta.
class PublicacionesRepositorio {
  PublicacionesRepositorio(this._api, {EventosService? eventos})
    : _eventos = eventos {
    _eventos?.eventos.listen(_alEvento);
  }

  final ApiService _api;
  final EventosService? _eventos;

  /// Avisa cuando se publica, edita o elimina, para que Inicio y Perfil se
  /// actualicen solos. Los me gusta no cuentan: ya se ven al instante.
  Listenable get cambios => _cambios;
  final _cambios = _Aviso();

  /// Cada cambio de los contadores de una publicación, para que las
  /// pantallas que la muestran coincidan sin volver a pedirla: un me gusta
  /// dado o quitado desde esta cuenta y confirmado por el servidor, o un
  /// evento en tiempo real de un me gusta o un comentario de cualquiera.
  Stream<CambioPublicacion> get contadores => _contadores.stream;
  final _contadores = StreamController<CambioPublicacion>.broadcast();

  /// Las publicaciones nuevas que otras personas hacen públicas, una por
  /// evento de tiempo real. No son un cambio de contadores: Inicio las cuenta
  /// para avisar y no las agrega a la lista por su cuenta.
  Stream<PublicacionNuevaRemota> get nuevas => _nuevas.stream;
  final _nuevas = StreamController<PublicacionNuevaRemota>.broadcast();

  /// Avisa cuando se restablece la conexión de tiempo real tras un corte: lo
  /// ocurrido entretanto no se reenvía, así que las pantallas vuelven a pedir
  /// lo que muestran.
  Stream<void> get reconectado => _eventos?.reconectado ?? const Stream.empty();

  void _alEvento(EventoTiempoReal evento) {
    switch (evento) {
      case PublicacionNuevaRemota():
        _nuevas.add(evento);
      case MeGustaRemoto():
        _contadores.add(
          CambioPublicacion(
            publicacionId: evento.publicacionId,
            meGusta: evento.meGusta,
          ),
        );
      case EventoComentario():
        _contadores.add(
          CambioPublicacion(
            publicacionId: evento.publicacionId,
            comentarios: evento.comentarios,
          ),
        );
    }
  }

  /// Publica el resultado de un procesamiento terminado. La foto no se
  /// vuelve a subir: el servidor usa la del procesamiento.
  Future<Publicacion> publicar({
    required String procesamientoId,
    required String texto,
    bool privada = false,
  }) async {
    final publicada = Publicacion.deJson(
      await _api.post(
        '/publicaciones',
        cuerpo: {
          'procesamientoId': procesamientoId,
          'texto': texto.trim(),
          'privada': privada,
        },
      ),
    );
    _cambios.avisar();
    return publicada;
  }

  /// Inicio: las publicaciones públicas de todas las personas, de la más
  /// nueva a la más antigua. Las privadas no aparecen, tampoco las mías.
  Future<Pagina<Publicacion>> inicio({String? cursor, int? limite}) =>
      _pagina('/publicaciones', cursor, limite);

  /// De la más nueva a la más antigua. Las privadas solo se incluyen en las
  /// de mi cuenta.
  Future<Pagina<Publicacion>> deUsuario(
    String usuarioId, {
    String? cursor,
    int? limite,
  }) => _pagina(
    '/usuarios/${Uri.encodeComponent(usuarioId)}/publicaciones',
    cursor,
    limite,
  );

  Future<Publicacion> publicacion(String id) async => Publicacion.deJson(
    await _api.get('/publicaciones/${Uri.encodeComponent(id)}'),
  );

  /// Da ([darMeGusta] verdadero) o quita mi me gusta. Repetir la operación no
  /// cambia el resultado.
  Future<EstadoMeGusta> meGusta(String id, {required bool darMeGusta}) async {
    final ruta = '/publicaciones/${Uri.encodeComponent(id)}/me-gusta';
    final estado = EstadoMeGusta.deJson(
      await (darMeGusta ? _api.put(ruta) : _api.delete(ruta)),
    );
    _contadores.add(CambioPublicacion.deEstado(estado));
    return estado;
  }

  /// Cambia el texto, la privacidad o ambos; solo se envía lo que no es
  /// nulo. Un texto vacío borra el anterior. Solo su autor puede hacerlo.
  Future<Publicacion> actualizar(
    String id, {
    String? texto,
    bool? privada,
  }) async {
    final actualizada = Publicacion.deJson(
      await _api.patch(
        '/publicaciones/${Uri.encodeComponent(id)}',
        cuerpo: {'texto': ?texto?.trim(), 'privada': ?privada},
      ),
    );
    _cambios.avisar();
    return actualizada;
  }

  /// Elimina la publicación con sus comentarios y me gusta. Solo su autor.
  Future<void> eliminar(String id) async {
    await _api.delete('/publicaciones/${Uri.encodeComponent(id)}');
    _cambios.avisar();
  }

  Future<Pagina<Publicacion>> _pagina(
    String ruta,
    String? cursor,
    int? limite,
  ) async => Pagina.deJson(
    await _api.get(
      ruta,
      consulta: {'limite': ?limite?.toString(), 'cursor': ?cursor},
    ),
    Publicacion.deJson,
  );
}

class _Aviso extends ChangeNotifier {
  void avisar() => notifyListeners();
}
