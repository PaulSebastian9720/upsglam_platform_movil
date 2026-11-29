import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/componentes/lista_paginada.dart';
import 'package:upsglam_movil/modelos/cambio_publicacion.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';
import 'package:upsglam_movil/repositorios/perfil_repositorio.dart';
import 'package:upsglam_movil/repositorios/publicaciones_repositorio.dart';
import 'package:upsglam_movil/repositorios/seguidos_repositorio.dart';

/// Inicio. La lista de publicaciones la guarda `ListaPaginada`; aquí se pide
/// cada página, se anotan los cambios que se hacen sobre una publicación
/// (me gusta, comentarios) y se decide cuándo volver a empezar.
class InicioController extends ChangeNotifier {
  InicioController(this._publicaciones, this._perfil, this._seguidos) {
    _publicaciones.cambios.addListener(recargar);
    _contadores = _publicaciones.contadores.listen(_alCambiarContadores);
    _reconectado = _publicaciones.reconectado.listen((_) => recargar());
    cargarSeguidos();
  }

  late final StreamSubscription<CambioPublicacion> _contadores;
  late final StreamSubscription<void> _reconectado;

  final PublicacionesRepositorio _publicaciones;
  final PerfilRepositorio _perfil;
  final SeguidosRepositorio _seguidos;

  /// Le dice a la lista que vuelva a pedir la primera página.
  final control = ControlListaPaginada();

  Set<String> _sigo = const {};

  /// Las publicaciones que cambiaron desde que se cargó la lista, por id.
  final _cambiadas = <String, Publicacion>{};

  /// Lo último que cambió en los contadores de cada publicación por algo que
  /// no se hizo desde esta pantalla: un me gusta dado en Ver publicación o un
  /// cambio de otra persona en tiempo real.
  final _desdeOtras = <String, CambioPublicacion>{};

  /// Publicaciones con un me gusta en camino: un segundo toque no envía otro.
  final _enviando = <String>{};

  bool _viva = true;

  /// Una página de Inicio, de la más nueva a la más antigua. El cursor es
  /// nulo en la primera.
  Future<Pagina<Publicacion>> pagina(String? cursor) =>
      _publicaciones.inicio(cursor: cursor);

  /// La publicación con los cambios que se hicieron desde esta pantalla.
  Publicacion visible(Publicacion publicacion) {
    final propia = _cambiadas[publicacion.id];
    if (propia != null) return propia;
    final cambio = _desdeOtras[publicacion.id];
    return cambio == null ? publicacion : cambio.aplicar(publicacion);
  }

  /// Un cambio de los contadores que viene de otra pantalla o del tiempo
  /// real se refleja aquí sin volver a pedir la lista. Los me gusta de esta
  /// pantalla ya se anotan al responder el servidor; mientras uno está en
  /// camino, lo que llegue sobre esa publicación se ignora, porque el total
  /// de la respuesta es el último.
  void _alCambiarContadores(CambioPublicacion cambio) {
    final id = cambio.publicacionId;
    final propio = cambio.meGusta != null || cambio.meGustaMio != null;
    final sinMeGusta = CambioPublicacion(
      publicacionId: id,
      comentarios: cambio.comentarios,
    );
    final aplicado = _enviando.contains(id) && propio ? sinMeGusta : cambio;
    _cambiar(() {
      final previo = _desdeOtras[id];
      _desdeOtras[id] = previo == null ? aplicado : previo.mezclar(aplicado);
      // Lo que se anotó antes desde esta pantalla queda viejo.
      final anotada = _cambiadas[id];
      if (anotada != null) _cambiadas[id] = aplicado.aplicar(anotada);
    });
  }

  bool esMia(Publicacion publicacion) => publicacion.autor.id == _perfil.miId;

  /// Nulo en las mías; así la tarjeta no muestra Seguir ni Siguiendo.
  bool? loSigo(Publicacion publicacion) =>
      esMia(publicacion) ? null : _sigo.contains(publicacion.autor.id);

  /// Se ve al instante en todas sus publicaciones; si falla, se deshace.
  Future<void> seguir(String autorId) async {
    if (_sigo.contains(autorId)) return; // un doble toque no envía dos veces
    _cambiar(() => _sigo = {..._sigo, autorId});
    try {
      await _seguidos.seguir(autorId);
    } catch (_) {
      _cambiar(() => _sigo = {..._sigo}..remove(autorId));
    }
  }

  /// A quién sigo, para mostrar Seguir o Siguiendo. Si falla, se conserva lo
  /// que había.
  Future<void> cargarSeguidos() async {
    try {
      final sigo = await _seguidos.todosLosSeguidos();
      _cambiar(() => _sigo = {for (final p in sigo) p.id});
    } catch (_) {
      // Se conserva lo que había.
    }
  }

  /// Vuelve a pedir Inicio desde el principio.
  void recargar() {
    _cambiadas.clear();
    _desdeOtras.clear();
    control.recargar();
    cargarSeguidos();
  }

  /// Se ve al instante; si el servidor responde con error, vuelve a como
  /// estaba. Con la respuesta, el total queda como lo cuenta el servidor.
  Future<void> alternarMeGusta(Publicacion publicacion) async {
    final antes = visible(publicacion);
    if (!_enviando.add(antes.id)) return; // un doble toque no envía dos veces
    _poner(
      antes.copyWith(
        meGustaMio: !antes.meGustaMio,
        meGusta: antes.meGusta + (antes.meGustaMio ? -1 : 1),
      ),
    );
    try {
      final estado = await _publicaciones.meGusta(
        antes.id,
        darMeGusta: !antes.meGustaMio,
      );
      _poner(
        visible(
          antes,
        ).copyWith(meGusta: estado.meGusta, meGustaMio: estado.meGustaMio),
      );
    } catch (_) {
      _poner(
        visible(
          antes,
        ).copyWith(meGusta: antes.meGusta, meGustaMio: antes.meGustaMio),
      );
    } finally {
      _enviando.remove(antes.id);
    }
  }

  /// Tras comentar solo cambia esa tarjeta, sin recargar todo.
  Future<void> actualizar(String id) async {
    try {
      _poner(await _publicaciones.publicacion(id));
    } catch (_) {
      // Si ya no existe, se quita en la próxima carga.
    }
  }

  void _poner(Publicacion publicacion) =>
      _cambiar(() => _cambiadas[publicacion.id] = publicacion);

  void _cambiar(VoidCallback cambio) {
    cambio();
    if (_viva) notifyListeners();
  }

  @override
  void dispose() {
    _publicaciones.cambios.removeListener(recargar);
    unawaited(_contadores.cancel());
    unawaited(_reconectado.cancel());
    _viva = false;
    super.dispose();
  }
}
