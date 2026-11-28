import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/estado_me_gusta.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';

/// Única fuente de las publicaciones. Los errores llegan como `FalloApi`;
/// una publicación que no existe o no es visible responde 404.
class PublicacionesRepositorio {
  PublicacionesRepositorio(this._api);

  final ApiService _api;

  /// Avisa cuando se publica, edita o elimina, para que Inicio y Perfil se
  /// actualicen solos. Los me gusta no cuentan: ya se ven al instante.
  Listenable get cambios => _cambios;
  final _cambios = _Aviso();

  /// Cada me gusta dado o quitado y confirmado por el servidor, para que las
  /// pantallas que muestran esa publicación coincidan sin volver a pedirla.
  Stream<EstadoMeGusta> get meGustas => _meGustas.stream;
  final _meGustas = StreamController<EstadoMeGusta>.broadcast();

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
    _meGustas.add(estado);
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
