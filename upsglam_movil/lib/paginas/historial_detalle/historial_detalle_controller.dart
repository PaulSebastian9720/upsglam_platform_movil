import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/fallo_guardado.dart';
import 'package:upsglam_movil/modelos/procesamiento.dart';
import 'package:upsglam_movil/modelos/resultado_filtro.dart';
import 'package:upsglam_movil/repositorios/procesamiento_repositorio.dart';

/// Cómo terminó el guardado del resultado en la galería.
enum ResultadoGuardar {
  guardada,

  /// La persona no dio acceso a la galería.
  sinPermiso,
  sinConexion,
  fallo,
}

class HistorialDetalleController extends ChangeNotifier {
  HistorialDetalleController(this._procesamientos, this._id) {
    cargar();
  }

  final ProcesamientoRepositorio _procesamientos;
  String _id;

  Procesamiento? _procesamiento;
  bool _cargando = false;
  bool _fallo = false;
  bool _verOriginal = false;
  bool _guardando = false;
  bool _reintentando = false;
  bool _viva = true;

  Procesamiento? get procesamiento => _procesamiento;
  bool get cargando => _cargando;
  bool get fallo => _fallo && _procesamiento == null;
  bool get guardando => _guardando;
  bool get reintentando => _reintentando;

  /// Hay resultado que mostrar: el filtro terminó bien.
  bool get lista =>
      _procesamiento?.estado == EstadoProcesamiento.lista &&
      _procesamiento?.resultado != null;

  /// El original sigue en el servidor y se puede pedir el filtro de nuevo.
  bool get puedeReintentar =>
      _procesamiento?.estado == EstadoProcesamiento.fallo &&
      _procesamiento?.original != null;

  /// La foto grande: el resultado, salvo que se elija ver la original. Nula
  /// si todavía no hay ninguna que mostrar.
  String? get foto {
    final p = _procesamiento;
    if (p == null) return null;
    return lista && !_verOriginal ? p.resultado : p.original;
  }

  /// Clave de caché de [foto].
  String? get claveFoto {
    final p = _procesamiento;
    if (p == null) return null;
    return lista && !_verOriginal ? p.resultadoClave : p.originalClave;
  }

  bool get viendoOriginal => !lista || _verOriginal;

  Future<void> cargar() async {
    if (_cargando) return;
    _cambiar(() {
      _cargando = true;
      _fallo = false;
    });
    try {
      final p = await _procesamientos.procesamiento(_id);
      _cambiar(() => _procesamiento = p);
    } catch (_) {
      _cambiar(() => _fallo = true);
    } finally {
      _cambiar(() => _cargando = false);
    }
  }

  void verOriginal() => _cambiar(() => _verOriginal = true);

  void verResultado() => _cambiar(() => _verOriginal = false);

  /// Guarda el resultado en la galería del teléfono. Nulo si no hay
  /// resultado o ya se está guardando: un doble toque guarda una sola vez.
  Future<ResultadoGuardar?> guardar() async {
    final p = _procesamiento;
    if (_guardando || p == null || !lista) return null;
    _cambiar(() => _guardando = true);
    try {
      await _procesamientos.guardarResultado(p);
      return ResultadoGuardar.guardada;
    } on FalloGuardado catch (e) {
      return e.sinPermiso
          ? ResultadoGuardar.sinPermiso
          : ResultadoGuardar.fallo;
    } on FalloApi catch (e) {
      return e.sinConexion
          ? ResultadoGuardar.sinConexion
          : ResultadoGuardar.fallo;
    } catch (_) {
      return ResultadoGuardar.fallo;
    } finally {
      _cambiar(() => _guardando = false);
    }
  }

  /// Pide de nuevo el mismo filtro con la misma foto. Si termina bien, la
  /// pantalla pasa a mostrar el procesamiento nuevo; el fallido sigue en el
  /// historial. Nulo si no se puede reintentar o ya hay un intento en curso.
  Future<ResultadoFiltro?> reintentar() async {
    final p = _procesamiento;
    if (_reintentando || p == null || !puedeReintentar) return null;
    _cambiar(() => _reintentando = true);
    try {
      final nuevo = await _procesamientos.reintentar(p);
      _cambiar(() {
        _procesamiento = nuevo;
        _id = nuevo.id;
        _verOriginal = false;
      });
      return nuevo.estado == EstadoProcesamiento.lista
          ? ResultadoFiltro.aplicado
          : ResultadoFiltro.fallo;
    } on FalloApi catch (e) {
      return ResultadoFiltro.deFallo(e);
    } catch (_) {
      return ResultadoFiltro.fallo;
    } finally {
      _cambiar(() => _reintentando = false);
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
