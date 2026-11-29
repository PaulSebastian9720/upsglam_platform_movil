import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/fallo_guardado.dart';
import 'package:upsglam_movil/modelos/foto_historial.dart';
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

/// La página de una foto del historial. Guarda en memoria la foto con todos
/// sus filtros y la ficha técnica de cada uno mientras la página está
/// abierta: elegir otro filtro, deslizar entre vistas o volver a uno ya visto
/// no pide nada al servidor. Se descarta al cerrar la página.
class HistorialDetalleController extends ChangeNotifier {
  HistorialDetalleController(this._procesamientos, String id)
    : _seleccion = id {
    cargar();
  }

  final ProcesamientoRepositorio _procesamientos;

  /// Id del filtro elegido: el que abrió la página y, luego, el que se toca.
  String _seleccion;

  FotoHistorial? _grupo;
  bool _cargando = false;
  bool _fallo = false;
  bool _verOriginal = false;
  bool _guardando = false;
  bool _reintentando = false;
  bool _viva = true;

  /// La foto con todos sus filtros, o nula mientras no llega.
  FotoHistorial? get grupo => _grupo;

  /// Los filtros de la foto, del más nuevo al más antiguo.
  List<Procesamiento> get procesamientos => _grupo?.procesamientos ?? const [];

  /// El filtro elegido, con su ficha técnica.
  Procesamiento? get procesamiento {
    final todos = procesamientos;
    if (todos.isEmpty) return null;
    return todos.firstWhere((p) => p.id == _seleccion, orElse: () => todos[0]);
  }

  bool get cargando => _cargando;
  bool get fallo => _fallo && _grupo == null;
  bool get guardando => _guardando;
  bool get reintentando => _reintentando;

  /// Hay resultado que mostrar: el filtro terminó bien.
  bool get lista =>
      procesamiento?.estado == EstadoProcesamiento.lista &&
      procesamiento?.resultado != null;

  /// El original sigue en el servidor y se puede pedir el filtro de nuevo.
  bool get puedeReintentar =>
      procesamiento?.estado == EstadoProcesamiento.fallo &&
      procesamiento?.original != null;

  /// La foto grande: el resultado, salvo que se elija ver la original. Nula
  /// si todavía no hay ninguna que mostrar.
  String? get foto {
    final p = procesamiento;
    if (p == null) return null;
    return lista && !_verOriginal ? p.resultado : p.original;
  }

  /// Clave de caché de [foto].
  String? get claveFoto {
    final p = procesamiento;
    if (p == null) return null;
    return lista && !_verOriginal ? p.resultadoClave : p.originalClave;
  }

  bool get viendoOriginal => !lista || _verOriginal;

  /// Pide la foto con todos sus filtros y la ficha técnica de cada uno. Se
  /// repite al volver de Publicar, para saber si ya se publicó.
  Future<void> cargar() async {
    if (_cargando) return;
    _cambiar(() {
      _cargando = true;
      _fallo = false;
    });
    try {
      final grupo = await _procesamientos.foto(_seleccion);
      _cambiar(() => _grupo = grupo);
    } catch (_) {
      _cambiar(() => _fallo = true);
    } finally {
      _cambiar(() => _cargando = false);
    }
  }

  /// Elige un filtro de la foto. No pide nada: ya está en memoria.
  void seleccionar(String id) {
    if (id == _seleccion && !_verOriginal) return;
    _cambiar(() {
      _seleccion = id;
      _verOriginal = false;
    });
  }

  void verOriginal() => _cambiar(() => _verOriginal = true);

  void verResultado() => _cambiar(() => _verOriginal = false);

  /// Guarda el resultado en la galería del teléfono. Nulo si no hay
  /// resultado o ya se está guardando: un doble toque guarda una sola vez.
  Future<ResultadoGuardar?> guardar() async {
    final p = procesamiento;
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
  /// página pasa a mostrar el filtro nuevo; el fallido sigue en el historial.
  /// Nulo si no se puede reintentar o ya hay un intento en curso.
  Future<ResultadoFiltro?> reintentar() async {
    final p = procesamiento;
    if (_reintentando || p == null || !puedeReintentar) return null;
    _cambiar(() => _reintentando = true);
    try {
      final nuevo = await _procesamientos.reintentar(p);
      _cambiar(() {
        _seleccion = nuevo.id;
        _verOriginal = false;
      });
      // El grupo en memoria no conoce el filtro nuevo: se vuelve a pedir.
      await _recargar();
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

  Future<void> _recargar() async {
    try {
      final grupo = await _procesamientos.foto(_seleccion);
      _cambiar(() => _grupo = grupo);
    } catch (_) {
      // Se conserva lo que ya estaba en memoria.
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
