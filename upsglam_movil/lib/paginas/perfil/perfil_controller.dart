import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/componentes/lista_paginada.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/modelos/perfil.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';
import 'package:upsglam_movil/repositorios/perfil_repositorio.dart';
import 'package:upsglam_movil/repositorios/publicaciones_repositorio.dart';

/// Mi perfil. La cabecera se guarda aquí; las publicaciones de la cuadrícula
/// las guarda `ListaPaginada` y aquí solo se pide cada página y se decide
/// cuándo volver a empezar.
class PerfilController extends ChangeNotifier {
  PerfilController(this._perfiles, this._publicaciones)
    : _perfil = _perfiles.perfilGuardado.value {
    _publicaciones.cambios.addListener(recargar);
    _perfiles.perfilGuardado.addListener(_alCambiarGuardado);
    cargar();
  }

  final PerfilRepositorio _perfiles;
  final PublicacionesRepositorio _publicaciones;

  /// Le dice a la cuadrícula que vuelva a pedir la primera página.
  final control = ControlListaPaginada();

  Perfil? _perfil;
  bool _cargando = false;
  bool _fallo = false;
  bool _viva = true;

  Perfil? get perfil => _perfil;
  bool get cargando => _cargando;

  /// Solo cuenta si no hay nada que mostrar; si ya había datos, se conservan.
  bool get fallo => _fallo && _perfil == null;

  /// Una página de mis publicaciones, con las privadas, de la más nueva a la
  /// más antigua. El cursor es nulo en la primera.
  Future<Pagina<Publicacion>> pagina(String? cursor) =>
      _publicaciones.deUsuario(_perfiles.miId, cursor: cursor);

  /// Muestra al instante lo recordado: una edición del perfil o una
  /// respuesta nueva del servidor llegan aquí sin esperar a [cargar].
  void _alCambiarGuardado() {
    final guardado = _perfiles.perfilGuardado.value;
    if (guardado != null) _cambiar(() => _perfil = guardado);
  }

  /// Vuelve a pedir la cabecera y las publicaciones desde el principio.
  void recargar() {
    control.recargar();
    cargar();
  }

  /// Al abrir se muestra lo recordado, si lo hay, mientras llega lo nuevo; al
  /// recargar también se mantiene lo que había.
  Future<void> cargar() async {
    if (_cargando) return;
    _cambiar(() {
      _cargando = true;
      _fallo = false;
    });
    try {
      final perfil = await _perfiles.miPerfil();
      _cambiar(() => _perfil = perfil);
    } catch (_) {
      _cambiar(() => _fallo = true);
    } finally {
      _cambiar(() => _cargando = false);
    }
  }

  void _cambiar(VoidCallback cambio) {
    cambio();
    if (_viva) notifyListeners();
  }

  @override
  void dispose() {
    _publicaciones.cambios.removeListener(recargar);
    _perfiles.perfilGuardado.removeListener(_alCambiarGuardado);
    _viva = false;
    super.dispose();
  }
}
