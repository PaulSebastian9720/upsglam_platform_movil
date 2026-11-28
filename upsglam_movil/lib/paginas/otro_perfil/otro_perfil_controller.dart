import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/componentes/lista_paginada.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/modelos/perfil.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';
import 'package:upsglam_movil/repositorios/perfil_repositorio.dart';
import 'package:upsglam_movil/repositorios/publicaciones_repositorio.dart';
import 'package:upsglam_movil/repositorios/seguidos_repositorio.dart';

class OtroPerfilController extends ChangeNotifier {
  OtroPerfilController(
    this._perfiles,
    this._publicaciones,
    this._seguidos,
    this.id,
  );

  final PerfilRepositorio _perfiles;
  final PublicacionesRepositorio _publicaciones;
  final SeguidosRepositorio _seguidos;
  final String id;

  /// Le dice a la cuadrícula que vuelva a pedir la primera página.
  final control = ControlListaPaginada();

  Perfil? _perfil;
  bool _cargando = false;
  bool _fallo = false;
  bool _enviando = false;
  bool _viva = true;

  /// Nulo mientras llega por primera vez.
  Perfil? get perfil => _perfil;

  bool get cargando => _cargando;
  bool get fallo => _fallo;

  /// Uno no se sigue a sí mismo.
  bool get esMio => id == _perfiles.miId;

  /// Una página de sus publicaciones; el servidor solo incluye las públicas.
  /// El cursor es nulo en la primera.
  Future<Pagina<Publicacion>> pagina(String? cursor) =>
      _publicaciones.deUsuario(id, cursor: cursor);

  /// Al recargar se mantiene lo que había mientras llega lo nuevo.
  Future<void> cargar() async {
    if (_cargando) return;
    _cambiar(() {
      _cargando = true;
      _fallo = false;
    });
    try {
      final perfil = await _perfiles.perfil(id);
      _cambiar(() => _perfil = perfil);
    } catch (_) {
      _cambiar(() => _fallo = true);
    } finally {
      _cambiar(() => _cargando = false);
    }
  }

  /// Cambia al instante y se deshace si no se pudo guardar.
  Future<void> alternarSeguir() async {
    final antes = _perfil;
    if (antes == null || esMio || _enviando) return;
    _enviando = true;
    final seguir = !antes.loSigo;
    _cambiar(
      () => _perfil = antes.copyWith(
        loSigo: seguir,
        seguidores: antes.seguidores + (seguir ? 1 : -1),
      ),
    );
    try {
      final nuevo = seguir
          ? await _seguidos.seguir(id)
          : await _seguidos.dejarDeSeguir(id);
      _cambiar(() => _perfil = nuevo);
    } catch (_) {
      _cambiar(() => _perfil = antes);
    } finally {
      _enviando = false;
    }
  }

  void _cambiar(VoidCallback cambio) {
    cambio();
    if (_viva) notifyListeners();
  }

  @override
  void dispose() {
    _viva = false;
    super.dispose();
  }
}
