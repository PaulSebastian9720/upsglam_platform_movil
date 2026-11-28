import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/modelos/perfil.dart';
import 'package:upsglam_movil/repositorios/perfil_repositorio.dart';
import 'package:upsglam_movil/repositorios/seguidos_repositorio.dart';

class SeguidoresController extends ChangeNotifier {
  SeguidoresController(this._seguidos, this._perfiles);

  final SeguidosRepositorio _seguidos;
  final PerfilRepositorio _perfiles;

  /// Las personas cuyo estado cambió desde que se cargó la lista, por id. La
  /// lista misma la guarda `ListaPaginada`; aquí solo se anota lo que cambia.
  final _cambiados = <String, Perfil>{};
  final _enviando = <String>{};
  bool _viva = true;

  /// Una página de las personas que me siguen. El cursor es nulo en la
  /// primera.
  Future<Pagina<Perfil>> pagina(String? cursor) =>
      _seguidos.seguidores(cursor: cursor);

  /// La persona con los cambios que se hicieron desde esta pantalla.
  Perfil visible(Perfil perfil) => _cambiados[perfil.id] ?? perfil;

  /// Cambia al instante y se deshace si no se pudo guardar. Un doble toque
  /// no envía dos veces.
  Future<void> alternar(Perfil perfil) async {
    final antes = visible(perfil);
    if (_enviando.contains(antes.id)) return;
    _enviando.add(antes.id);
    final seguir = !antes.loSigo;
    _poner(
      antes.copyWith(
        loSigo: seguir,
        seguidores: antes.seguidores + (seguir ? 1 : -1),
      ),
    );
    try {
      _poner(
        seguir
            ? await _seguidos.seguir(antes.id)
            : await _seguidos.dejarDeSeguir(antes.id),
      );
    } catch (_) {
      _poner(antes);
    } finally {
      _enviando.remove(antes.id);
    }
  }

  /// Vuelve a pedir una persona, por si cambió al abrir su perfil. Si falla,
  /// se conserva lo que había.
  Future<void> actualizar(String id) async {
    try {
      _poner(await _perfiles.perfil(id));
    } catch (_) {
      // Se conserva lo que había.
    }
  }

  void _poner(Perfil perfil) {
    _cambiados[perfil.id] = perfil;
    if (_viva) notifyListeners();
  }

  @override
  void dispose() {
    _viva = false;
    super.dispose();
  }
}
