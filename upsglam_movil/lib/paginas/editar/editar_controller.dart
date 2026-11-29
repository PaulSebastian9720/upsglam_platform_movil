import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/procesamiento.dart';
import 'package:upsglam_movil/modelos/resultado_filtro.dart';
import 'package:upsglam_movil/repositorios/procesamiento_repositorio.dart';

class EditarController extends ChangeNotifier {
  EditarController(this._procesamientos, Foto foto)
    : _original = foto.ruta,
      _foto = foto;

  final ProcesamientoRepositorio _procesamientos;

  /// La foto tomada o elegida, que nunca cambia: cada filtro se pide sobre
  /// ella.
  final String _original;

  Foto _foto;

  /// La foto sin procesar, en el teléfono.
  String get rutaOriginal => _original;

  /// La foto que se verá y se publicará: la original o el resultado del
  /// filtro elegido.
  Foto get foto => _foto;

  /// Solo un filtro aplicado por el servidor se puede publicar: la publicación
  /// usa su procesamiento. La foto original sin filtro no.
  bool get sePuedePublicar => _foto.procesamientoId != null;

  Procesamiento? _resultado;

  /// El resultado del filtro elegido, si ya se aplicó.
  Procesamiento? get resultado => _resultado;

  Filtro? _aplicando;

  /// El filtro que el servidor está aplicando, si hay uno.
  Filtro? get aplicando => _aplicando;

  /// El filtro marcado en la rueda: el que se aplica o el último aplicado.
  Filtro get elegido => _aplicando ?? _foto.filtro;

  bool _cerrado = false;

  /// Los filtros ya aplicados a esta foto, con su procesamiento. Vive en
  /// memoria mientras vive el controlador, es decir, durante todo el flujo de
  /// publicación (Editar, Publicar y la vuelta a Editar), y se descarta al
  /// publicar, al elegir otra foto o al salir.
  final _aplicados = <Filtro, Procesamiento>{};

  /// Cuántos filtros hay guardados.
  @visibleForTesting
  int get guardados => _aplicados.length;

  /// Elige [filtro]. Original muestra la foto sin procesar; un filtro ya
  /// aplicado muestra su resultado guardado sin pedir nada; los demás se
  /// piden al servidor y el resultado reemplaza a la foto en pantalla. Mientras
  /// hay una solicitud en curso, otro toque, sea en el mismo filtro o en otro,
  /// no envía nada y devuelve nulo.
  ///
  /// El primer filtro sube la foto; desde el segundo se envía solo el id de
  /// uno de los procesamientos ya aplicados, para que el servidor reutilice su
  /// original. Si el primero falló, no hay ninguno y se vuelve a subir la foto.
  ///
  /// Si el intento falla, la selección vuelve a la anterior y se devuelve el
  /// motivo; repetir [elegirFiltro] con el mismo filtro lo reintenta.
  Future<ResultadoFiltro?> elegirFiltro(Filtro filtro) async {
    if (_aplicando != null) return null;
    if (filtro == Filtro.original) {
      _resultado = null;
      _foto = Foto(ruta: _original);
      notifyListeners();
      return ResultadoFiltro.aplicado;
    }
    if (filtro == _foto.filtro && _resultado != null) return null;
    final guardado = _aplicados[filtro];
    if (guardado != null) {
      _mostrar(filtro, guardado);
      notifyListeners();
      return ResultadoFiltro.aplicado;
    }
    _aplicando = filtro;
    notifyListeners();
    try {
      final procesamiento = await _pedir(filtro);
      if (procesamiento.estado != EstadoProcesamiento.lista ||
          procesamiento.resultado == null) {
        return ResultadoFiltro.fallo;
      }
      if (!_cerrado) {
        _aplicados[filtro] = procesamiento;
        _mostrar(filtro, procesamiento);
      }
      return ResultadoFiltro.aplicado;
    } on FalloApi catch (e) {
      return ResultadoFiltro.deFallo(e);
    } catch (_) {
      return ResultadoFiltro.fallo;
    } finally {
      _aplicando = null;
      _avisar();
    }
  }

  /// Pide [filtro] al servidor. Con un procesamiento ya aplicado envía su id;
  /// si el servidor ya no lo encuentra (404), lo guardado no sirve de origen:
  /// se descarta y se vuelve a subir la foto, una sola vez.
  Future<Procesamiento> _pedir(Filtro filtro) async {
    final origen = _aplicados.values.firstOrNull;
    if (origen == null) {
      return _procesamientos.aplicar(ruta: _original, filtro: filtro);
    }
    try {
      return await _procesamientos.aplicar(
        originalDe: origen.id,
        filtro: filtro,
      );
    } on FalloApi catch (e) {
      if (e.estado != 404) rethrow;
      _aplicados.clear();
      return _procesamientos.aplicar(ruta: _original, filtro: filtro);
    }
  }

  void _mostrar(Filtro filtro, Procesamiento procesamiento) {
    _resultado = procesamiento;
    _foto = Foto(
      ruta: procesamiento.resultado!,
      filtro: filtro,
      procesamientoId: procesamiento.id,
    );
  }

  void _avisar() {
    if (!_cerrado) notifyListeners();
  }

  @override
  void dispose() {
    _cerrado = true;
    _aplicados.clear();
    super.dispose();
  }
}
