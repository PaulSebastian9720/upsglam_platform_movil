import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/componentes/lista_paginada.dart';
import 'package:upsglam_movil/modelos/comentario.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/repositorios/comentarios_repositorio.dart';

/// Los comentarios de una publicación. Las páginas, del más antiguo al más
/// nuevo, las guarda `ListaPaginada`; los comentarios que escribo desde aquí
/// se guardan aparte y se muestran al final, para que aparezcan junto al
/// campo de escribir aunque aún falten páginas por cargar.
class ComentariosController extends ChangeNotifier {
  ComentariosController(this._comentarios, this.publicacionId);

  final ComentariosRepositorio _comentarios;
  final String publicacionId;

  /// Le dice a la lista que vuelva a pedir la primera página.
  final control = ControlListaPaginada();

  final _propios = <Comentario>[];

  /// Ids de los comentarios que ya llegaron en una página.
  final _vistos = <String>{};
  bool _enviando = false;
  bool _falloEnvio = false;
  bool _viva = true;

  /// Los comentarios que escribí aquí y que ninguna página ha traído aún,
  /// en orden: se muestran al final de la lista. Cuando una página trae uno,
  /// pasa a mostrarse en su lugar y deja de aparecer aquí.
  List<Comentario> get alFinal => [
    for (final c in _propios)
      if (!_vistos.contains(c.id)) c,
  ];

  bool get enviando => _enviando;

  /// El servidor rechazó el último comentario o no hubo conexión; el texto
  /// escrito se conserva para volver a intentar.
  bool get falloEnvio => _falloEnvio;

  /// Borra el aviso de fallo, por ejemplo cuando se edita el texto.
  void limpiarFallo() {
    if (_falloEnvio) _cambiar(() => _falloEnvio = false);
  }

  /// Una página de comentarios, del más antiguo al más nuevo. El cursor es
  /// nulo en la primera.
  Future<Pagina<Comentario>> pagina(String? cursor) async {
    final pagina = await _comentarios.dePublicacion(
      publicacionId,
      cursor: cursor,
    );
    final traidos = pagina.elementos.map((c) => c.id).toSet();
    final repetido = _propios.any((c) => traidos.contains(c.id));
    _vistos.addAll(traidos);
    if (repetido && _viva) notifyListeners();
    return pagina;
  }

  /// Verdadero si se publicó. Un doble toque no lo envía dos veces. Si el
  /// servidor lo rechaza o no hay conexión, devuelve falso y [falloEnvio]
  /// queda activo.
  Future<bool> enviar(String texto) async {
    if (_enviando || texto.trim().isEmpty) return false;
    _cambiar(() {
      _enviando = true;
      _falloEnvio = false;
    });
    try {
      final nuevo = await _comentarios.comentar(publicacionId, texto);
      _cambiar(() => _propios.add(nuevo));
      return true;
    } catch (_) {
      _cambiar(() => _falloEnvio = true);
      return false;
    } finally {
      _cambiar(() => _enviando = false);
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
