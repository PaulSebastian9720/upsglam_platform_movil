import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/componentes/lista_paginada.dart';
import 'package:upsglam_movil/modelos/comentario.dart';
import 'package:upsglam_movil/modelos/evento_tiempo_real.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/repositorios/comentarios_repositorio.dart';

/// Los comentarios de una publicación. Las páginas, del más antiguo al más
/// nuevo, las guarda `ListaPaginada`; los comentarios que escribo desde aquí
/// y los que otras personas escriben mientras la hoja está abierta (tiempo
/// real) se guardan aparte y se muestran al final, para que aparezcan junto
/// al campo de escribir aunque aún falten páginas por cargar.
///
/// Cada comentario se muestra una sola vez aunque llegue por varios caminos:
/// la respuesta de enviarlo, el evento en tiempo real y una página.
class ComentariosController extends ChangeNotifier {
  ComentariosController(this._comentarios, this.publicacionId) {
    _eventos = _comentarios.eventos.listen(_alEvento);
    _reconectado = _comentarios.reconectado.listen((_) => _recargar());
  }

  late final StreamSubscription<EventoComentario> _eventos;
  late final StreamSubscription<void> _reconectado;

  final ComentariosRepositorio _comentarios;
  final String publicacionId;

  /// Le dice a la lista que vuelva a pedir la primera página.
  final control = ControlListaPaginada();

  /// Los comentarios que llegaron sin una página: los míos al enviarlos y los
  /// de otras personas por tiempo real, en orden de llegada.
  final _nuevos = <Comentario>[];

  /// Ids de los comentarios que ya llegaron en una página.
  final _vistos = <String>{};

  /// Ids de los comentarios que se eliminaron mientras la hoja estaba abierta;
  /// no se muestran aunque una página ya los hubiera traído.
  final _eliminados = <String>{};

  /// Ya llegó la primera página, así que la lista vacía es un hecho y no un
  /// resultado que aún se espera.
  bool _cargada = false;
  bool _enviando = false;
  bool _falloEnvio = false;
  bool _viva = true;

  /// Los comentarios nuevos que ninguna página ha traído aún, en orden: se
  /// muestran al final de la lista. Cuando una página trae uno, pasa a
  /// mostrarse en su lugar y deja de aparecer aquí.
  List<Comentario> get alFinal => [
    for (final c in _nuevos)
      if (!_vistos.contains(c.id)) c,
  ];

  /// Verdadero cuando no hay ningún comentario que mostrar: la primera página
  /// llegó y todo lo que trajo se eliminó, o no trajo nada y tampoco ha
  /// llegado uno nuevo. La página muestra entonces el estado vacío.
  bool get sinComentarios =>
      _cargada &&
      alFinal.isEmpty &&
      _vistos.every((id) => _eliminados.contains(id));

  /// La primera página llegó sin ningún comentario.
  bool get primeraVacia => _cargada && _vistos.isEmpty;

  /// Verdadero si el comentario se eliminó y no debe mostrarse.
  bool eliminado(Comentario comentario) => _eliminados.contains(comentario.id);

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
    final repetido = _nuevos.any((c) => traidos.contains(c.id));
    _vistos.addAll(traidos);
    final primera = !_cargada;
    _cargada = true;
    if ((repetido || primera) && _viva) notifyListeners();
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
      // El evento propio pudo llegar antes que la respuesta.
      _cambiar(() => _agregar(nuevo));
      return true;
    } catch (_) {
      _cambiar(() => _falloEnvio = true);
      return false;
    } finally {
      _cambiar(() => _enviando = false);
    }
  }

  /// Anota un comentario nuevo, salvo que ya esté anotado, se haya visto en
  /// una página o se haya eliminado.
  void _agregar(Comentario comentario) {
    final id = comentario.id;
    if (_vistos.contains(id) || _eliminados.contains(id)) return;
    if (_nuevos.any((c) => c.id == id)) return;
    _nuevos.add(comentario);
  }

  void _alEvento(EventoComentario evento) {
    if (evento.publicacionId != publicacionId) return;
    switch (evento) {
      case ComentarioNuevoRemoto():
        _cambiar(() => _agregar(evento.comentario));
      case ComentarioEliminadoRemoto():
        _cambiar(() {
          _eliminados.add(evento.comentarioId);
          _nuevos.removeWhere((c) => c.id == evento.comentarioId);
        });
    }
  }

  /// Tras un corte de la conexión no se reenvía lo ocurrido: se vuelve a
  /// empezar desde la primera página, como al abrir la hoja.
  void _recargar() {
    _nuevos.clear();
    _vistos.clear();
    _eliminados.clear();
    _cargada = false;
    control.recargar();
    if (_viva) notifyListeners();
  }

  void _cambiar(VoidCallback cambio) {
    cambio();
    if (_viva) notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_eventos.cancel());
    unawaited(_reconectado.cancel());
    _viva = false;
    super.dispose();
  }
}
