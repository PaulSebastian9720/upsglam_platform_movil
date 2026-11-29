import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/cambio_publicacion.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';
import 'package:upsglam_movil/repositorios/publicaciones_repositorio.dart';

class PublicacionController extends ChangeNotifier {
  PublicacionController(this._publicaciones, this.id) {
    _contadores = _publicaciones.contadores.listen(_alCambiarContadores);
    _reconectado = _publicaciones.reconectado.listen((_) => cargar());
  }

  final PublicacionesRepositorio _publicaciones;
  final String id;

  late final StreamSubscription<CambioPublicacion> _contadores;
  late final StreamSubscription<void> _reconectado;

  Publicacion? _publicacion;
  bool _cargando = false;
  bool _fallo = false;
  bool _noExiste = false;
  bool _enviando = false;
  bool _viva = true;

  /// Nula mientras llega por primera vez.
  Publicacion? get publicacion => _publicacion;
  bool get cargando => _cargando;
  bool get fallo => _fallo;

  /// Se borró, por ejemplo desde Editar publicación.
  bool get noExiste => _noExiste;

  /// Al recargar se mantiene lo que había mientras llega lo nuevo.
  Future<void> cargar() async {
    if (_cargando) return;
    _cambiar(() {
      _cargando = true;
      _fallo = false;
    });
    try {
      final nueva = await _publicaciones.publicacion(id);
      _cambiar(() {
        _publicacion = nueva;
        _noExiste = false;
      });
    } on FalloApi catch (e) {
      if (e.estado != 404) {
        _cambiar(() => _fallo = true);
        return;
      }
      // Ya no existe o dejó de ser visible para mí.
      _cambiar(() {
        _publicacion = null;
        _noExiste = true;
      });
    } catch (_) {
      _cambiar(() => _fallo = true);
    } finally {
      _cambiar(() => _cargando = false);
    }
  }

  /// Se ve al instante; si el servidor responde con error, vuelve a como
  /// estaba. Con la respuesta, el total queda como lo cuenta el servidor.
  Future<void> alternarMeGusta() async {
    final antes = _publicacion;
    if (antes == null || _enviando) return; // un doble toque no envía dos
    _enviando = true;
    _cambiar(
      () => _publicacion = antes.copyWith(
        meGustaMio: !antes.meGustaMio,
        meGusta: antes.meGusta + (antes.meGustaMio ? -1 : 1),
      ),
    );
    try {
      final estado = await _publicaciones.meGusta(
        antes.id,
        darMeGusta: !antes.meGustaMio,
      );
      _cambiar(
        () => _publicacion = _publicacion?.copyWith(
          meGusta: estado.meGusta,
          meGustaMio: estado.meGustaMio,
        ),
      );
    } catch (_) {
      _cambiar(
        () => _publicacion = _publicacion?.copyWith(
          meGusta: antes.meGusta,
          meGustaMio: antes.meGustaMio,
        ),
      );
    } finally {
      _enviando = false;
    }
  }

  /// Un me gusta o un comentario de otra persona, en tiempo real, o un me
  /// gusta mío dado desde otra pantalla, se refleja sin volver a pedir la
  /// publicación. Mientras un me gusta mío está en camino se ignoran los
  /// cambios de me gusta: el total de la respuesta es el último.
  void _alCambiarContadores(CambioPublicacion cambio) {
    final actual = _publicacion;
    if (cambio.publicacionId != id || actual == null) return;
    final propio = cambio.meGusta != null || cambio.meGustaMio != null;
    _cambiar(
      () => _publicacion = (_enviando && propio)
          ? actual.copyWith(comentarios: cambio.comentarios)
          : cambio.aplicar(actual),
    );
  }

  void _cambiar(VoidCallback cambio) {
    cambio();
    if (_viva) notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_contadores.cancel());
    unawaited(_reconectado.cancel());
    _viva = false;
    super.dispose();
  }
}
