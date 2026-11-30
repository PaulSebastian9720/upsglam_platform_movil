import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/componentes/lista_paginada.dart';
import 'package:upsglam_movil/modelos/cambio_publicacion.dart';
import 'package:upsglam_movil/modelos/evento_tiempo_real.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';
import 'package:upsglam_movil/repositorios/perfil_repositorio.dart';
import 'package:upsglam_movil/repositorios/publicaciones_repositorio.dart';
import 'package:upsglam_movil/repositorios/seguidos_repositorio.dart';

/// Inicio. La lista de publicaciones la guarda `ListaPaginada`; aquí se pide
/// cada página, se anotan los cambios que se hacen sobre una publicación
/// (me gusta, comentarios) y se decide cuándo volver a empezar.
///
/// También cuenta las publicaciones nuevas de otras personas que llegan en
/// tiempo real, para avisarlas sin tocar la lista: solo se agregan al
/// recargar. Los avisos se guardan en memoria aunque Inicio no esté a la
/// vista, y se descartan al recargar y al cerrar la sesión, que cierra este
/// controlador.
class InicioController extends ChangeNotifier {
  InicioController(this._publicaciones, this._perfil, this._seguidos) {
    _publicaciones.cambios.addListener(recargar);
    _contadores = _publicaciones.contadores.listen(_alCambiarContadores);
    _reconectado = _publicaciones.reconectado.listen((_) => recargar());
    _nuevas = _publicaciones.nuevas.listen(_alLlegarNueva);
    cargarSeguidos();
  }

  late final StreamSubscription<CambioPublicacion> _contadores;
  late final StreamSubscription<void> _reconectado;
  late final StreamSubscription<PublicacionNuevaRemota> _nuevas;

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

  /// Las publicaciones nuevas avisadas y aún no cargadas, por id: sin
  /// repetidos.
  final _pendientes = <String>{};

  /// Las publicaciones que la lista ya trajo desde la última recarga. Una
  /// publicación que ya se ve no cuenta como nueva, aunque su aviso llegue
  /// tarde.
  final _cargadas = <String>{};

  bool _viva = true;

  /// Cuántas publicaciones nuevas hay por mostrar. Cero oculta el aviso.
  int get nuevas => _pendientes.length;

  /// El indicador de recarga se ve al menos este tiempo, aunque los datos
  /// lleguen antes.
  static const recargaMinima = Duration(seconds: 2);

  /// Una página de Inicio, de la más nueva a la más antigua. El cursor es
  /// nulo en la primera. Lo que la página trae deja de ser un aviso
  /// pendiente: ya se ve.
  Future<Pagina<Publicacion>> pagina(String? cursor) async {
    final pagina = await _publicaciones.inicio(cursor: cursor);
    final ids = [for (final p in pagina.elementos) p.id];
    _cargadas.addAll(ids);
    if (_pendientes.any(ids.contains)) {
      _cambiar(() => _pendientes.removeAll(ids));
    }
    return pagina;
  }

  /// Anota una publicación nueva de otra persona. Se ignora la de mi propia
  /// cuenta, la que ya se ve en la lista y la que ya estaba anotada.
  void _alLlegarNueva(PublicacionNuevaRemota evento) {
    final id = evento.publicacionId;
    if (evento.autorId == _perfil.miId || _cargadas.contains(id)) return;
    if (_pendientes.contains(id)) return;
    _cambiar(() => _pendientes.add(id));
  }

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

  /// Vuelve a pedir Inicio desde el principio y descarta el aviso de
  /// publicaciones nuevas, porque la lista nueva ya las trae. El futuro
  /// termina cuando llega la primera página, o falla.
  Future<void> recargar() {
    _cambiadas.clear();
    _desdeOtras.clear();
    _cargadas.clear();
    final llega = control.recargar();
    cargarSeguidos();
    _cambiar(_pendientes.clear);
    return llega;
  }

  /// Recarga al deslizar hacia abajo: el indicador se mantiene al menos
  /// [recargaMinima] y, si la recarga tarda más, hasta que termine.
  Future<void> recargarDeslizando() async {
    final minimo = Future<void>.delayed(recargaMinima);
    await recargar();
    await minimo;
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
    unawaited(_nuevas.cancel());
    _viva = false;
    super.dispose();
  }
}
