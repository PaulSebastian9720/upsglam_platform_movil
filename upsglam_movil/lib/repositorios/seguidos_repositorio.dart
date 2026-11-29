import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/modelos/perfil.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';
import 'package:upsglam_movil/servicios/sesion/sesion_service.dart';

/// Única fuente de las relaciones de seguimiento. Los errores llegan como
/// `FalloApi`.
class SeguidosRepositorio {
  SeguidosRepositorio(this._api, this._sesion);

  final ApiService _api;
  final SesionService _sesion;

  /// Límite que admite el backend por página.
  static const maximoPorPagina = 50;

  /// Avisa cada vez que se sigue o se deja de seguir a alguien.
  Listenable get cambios => _cambios;
  final _cambios = _Aviso();

  /// Las personas que me siguen, de la relación más reciente a la más
  /// antigua. El backend solo muestra los seguidores de la propia cuenta.
  Future<Pagina<Perfil>> seguidores({String? cursor, int? limite}) async =>
      _pagina(
        '/usuarios/${Uri.encodeComponent(_sesion.usuarioId ?? '')}/seguidores',
        cursor,
        limite,
      );

  /// Las personas que sigo, de la relación más reciente a la más antigua.
  Future<Pagina<Perfil>> seguidos({String? cursor, int? limite}) =>
      _pagina('/yo/seguidos', cursor, limite);

  /// Todas las personas que sigo, pidiendo las páginas una tras otra.
  Future<List<Perfil>> todosLosSeguidos() async {
    final todos = <Perfil>[];
    String? cursor;
    do {
      final pagina = await seguidos(cursor: cursor, limite: maximoPorPagina);
      todos.addAll(pagina.elementos);
      cursor = pagina.hayMas ? pagina.siguienteCursor : null;
    } while (cursor != null);
    return todos;
  }

  Future<Perfil> seguir(String id) async {
    final perfil = Perfil.deJson(
      await _api.put('/usuarios/${Uri.encodeComponent(id)}/seguir'),
    );
    _cambios.avisar();
    return perfil;
  }

  Future<Perfil> dejarDeSeguir(String id) async {
    final perfil = Perfil.deJson(
      await _api.delete('/usuarios/${Uri.encodeComponent(id)}/seguir'),
    );
    _cambios.avisar();
    return perfil;
  }

  Future<Pagina<Perfil>> _pagina(
    String ruta,
    String? cursor,
    int? limite,
  ) async => Pagina.deJson(
    await _api.get(
      ruta,
      consulta: {'limite': ?limite?.toString(), 'cursor': ?cursor},
    ),
    Perfil.deJson,
  );
}

class _Aviso extends ChangeNotifier {
  void avisar() => notifyListeners();
}
