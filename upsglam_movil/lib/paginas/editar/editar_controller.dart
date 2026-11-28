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

  /// Elige [filtro]. Original muestra la foto sin procesar; los demás se
  /// piden al servidor con la foto original y el resultado reemplaza a la
  /// foto en pantalla. Mientras hay una solicitud en curso, otro toque, sea
  /// en el mismo filtro o en otro, no envía nada y devuelve nulo.
  ///
  /// Si el intento falla, la selección vuelve a la anterior y se devuelve el
  /// motivo; repetir [elegirFiltro] con el mismo filtro lo reintenta con la
  /// misma foto.
  Future<ResultadoFiltro?> elegirFiltro(Filtro filtro) async {
    if (_aplicando != null) return null;
    if (filtro == Filtro.original) {
      _resultado = null;
      _foto = Foto(ruta: _original);
      notifyListeners();
      return ResultadoFiltro.aplicado;
    }
    if (filtro == _foto.filtro && _resultado != null) return null;
    _aplicando = filtro;
    notifyListeners();
    try {
      final procesamiento = await _procesamientos.aplicar(
        ruta: _original,
        filtro: filtro,
      );
      final url = procesamiento.resultado;
      if (procesamiento.estado != EstadoProcesamiento.lista || url == null) {
        return ResultadoFiltro.fallo;
      }
      _resultado = procesamiento;
      _foto = Foto(
        ruta: url,
        filtro: filtro,
        procesamientoId: procesamiento.id,
      );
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

  void _avisar() {
    if (!_cerrado) notifyListeners();
  }

  @override
  void dispose() {
    _cerrado = true;
    super.dispose();
  }
}
