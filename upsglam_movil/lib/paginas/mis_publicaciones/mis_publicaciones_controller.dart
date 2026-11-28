import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/componentes/lista_paginada.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';
import 'package:upsglam_movil/repositorios/perfil_repositorio.dart';
import 'package:upsglam_movil/repositorios/publicaciones_repositorio.dart';

/// Mis publicaciones. La lista la guarda `ListaPaginada`; aquí se pide cada
/// página, se anotan los cambios de privacidad y se decide cuándo volver a
/// empezar.
class MisPublicacionesController extends ChangeNotifier {
  MisPublicacionesController(this._perfiles, this._publicaciones) {
    _publicaciones.cambios.addListener(_alCambiar);
  }

  final PerfilRepositorio _perfiles;
  final PublicacionesRepositorio _publicaciones;

  /// Le dice a la cuadrícula que vuelva a pedir la primera página.
  final control = ControlListaPaginada();

  /// Las publicaciones cuya privacidad cambió desde que se cargó la lista,
  /// por id.
  final _cambiadas = <String, Publicacion>{};

  /// Publicaciones cuya privacidad se está cambiando.
  final _cambiando = <String>{};

  bool _cerrado = false;

  /// Una página de mis publicaciones, con las privadas, de la más nueva a la
  /// más antigua. El cursor es nulo en la primera.
  Future<Pagina<Publicacion>> pagina(String? cursor) =>
      _publicaciones.deUsuario(_perfiles.miId, cursor: cursor);

  /// La publicación con los cambios que se hicieron desde esta pantalla.
  Publicacion visible(Publicacion publicacion) =>
      _cambiadas[publicacion.id] ?? publicacion;

  /// Editar o eliminar una publicación desde otra pantalla cambia la lista.
  /// Los cambios de privacidad hechos aquí no la recargan: ya se ven.
  void _alCambiar() {
    if (_cambiando.isEmpty) recargar();
  }

  /// Vuelve a pedir la lista desde el principio.
  void recargar() {
    _cambiadas.clear();
    control.recargar();
  }

  /// El cambio se ve al instante y se deshace si no se pudo guardar.
  Future<void> alternarPrivacidad(Publicacion original) async {
    final antes = visible(original);
    if (!_cambiando.add(antes.id)) return;
    final privada = !antes.privada;
    _poner(antes.copyWith(privada: privada));
    try {
      _poner(await _publicaciones.actualizar(antes.id, privada: privada));
    } catch (_) {
      _poner(antes);
    } finally {
      _cambiando.remove(antes.id);
    }
  }

  void _poner(Publicacion publicacion) {
    _cambiadas[publicacion.id] = publicacion;
    if (!_cerrado) notifyListeners();
  }

  @override
  void dispose() {
    _publicaciones.cambios.removeListener(_alCambiar);
    _cerrado = true;
    super.dispose();
  }
}
