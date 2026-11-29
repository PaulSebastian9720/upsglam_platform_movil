import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/nivel_filtro.dart';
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

  NivelFiltro? _aplicandoNivel;

  /// El nivel que el servidor está aplicando, si el filtro tiene niveles.
  NivelFiltro? get aplicandoNivel => _aplicandoNivel;

  Filtro? _abierto;

  /// El filtro con niveles cuya fila de miniaturas está a la vista: el último
  /// que se tocó. Nulo si el último toque fue en Original o en un filtro sin
  /// niveles.
  Filtro? get abierto => _abierto;

  NivelFiltro? _marcado;

  /// El nivel marcado en la fila: el que se aplica o el que se aplicó al
  /// tocarlo. Al abrir un filtro no hay ninguno marcado.
  NivelFiltro? get marcado => _marcado;

  NivelFiltro? _nivelFoto;

  /// El filtro marcado en la rueda: el que se aplica, el que se abrió o el
  /// último aplicado.
  Filtro get elegido => _aplicando ?? _abierto ?? _foto.filtro;

  bool _cerrado = false;

  /// Las variantes ya aplicadas a esta foto, cada una con su procesamiento: la
  /// clave es el filtro y el valor de su nivel (nulo si no tiene). Vive en
  /// memoria mientras vive el controlador, es decir, durante todo el flujo de
  /// publicación (Editar, Publicar y la vuelta a Editar), y se descarta al
  /// publicar, al elegir otra foto o al salir.
  final _aplicados = <({Filtro filtro, String? nivel}), Procesamiento>{};

  /// Cuántas variantes hay guardadas.
  @visibleForTesting
  int get guardados => _aplicados.length;

  /// Toca la rueda de [filtro] o una miniatura de su fila. Mientras hay una
  /// solicitud en curso, otro toque, sea en el mismo filtro o en otro, no envía
  /// nada y devuelve nulo.
  ///
  /// - Original muestra la foto sin procesar.
  /// - Un filtro con niveles, sin [nivel], solo abre su fila de miniaturas: no
  ///   marca ningún nivel, no cambia la foto y no llama al servidor.
  /// - Un filtro con [nivel] aplica esa variante.
  /// - Un filtro sin niveles se aplica directamente.
  ///
  /// Una variante ya aplicada muestra su resultado guardado sin pedir nada.
  /// El primer filtro sube la foto; desde el segundo se envía solo el id de
  /// uno de los procesamientos ya aplicados, para que el servidor reutilice su
  /// original. Si el primero falló, no hay ninguno y se vuelve a subir la foto.
  ///
  /// Si el intento falla, la foto sigue siendo la anterior y se devuelve el
  /// motivo; repetir [elegirFiltro] con los mismos argumentos lo reintenta.
  Future<ResultadoFiltro?> elegirFiltro(
    Filtro filtro, {
    NivelFiltro? nivel,
  }) async {
    if (_aplicando != null) return null;
    assert(
      nivel == null || nivel.filtro == filtro,
      'El nivel $nivel no es de ${filtro.name}',
    );
    if (filtro == Filtro.original) {
      _abierto = null;
      _marcado = null;
      _nivelFoto = null;
      _resultado = null;
      _foto = Foto(ruta: _original);
      notifyListeners();
      return ResultadoFiltro.aplicado;
    }
    if (filtro.niveles.isNotEmpty && nivel == null) {
      _abierto = filtro;
      _marcado = null;
      notifyListeners();
      return null;
    }
    _abierto = filtro.niveles.isEmpty ? null : filtro;
    if (filtro == _foto.filtro && nivel == _nivelFoto && _resultado != null) {
      _marcado = nivel;
      notifyListeners();
      return null;
    }
    final guardado = _aplicados[(filtro: filtro, nivel: nivel?.valor)];
    if (guardado != null) {
      _mostrar(filtro, nivel, guardado);
      notifyListeners();
      return ResultadoFiltro.aplicado;
    }
    _aplicando = filtro;
    _aplicandoNivel = nivel;
    _marcado = nivel;
    notifyListeners();
    try {
      final procesamiento = await _pedir(filtro, nivel);
      if (procesamiento.estado != EstadoProcesamiento.lista ||
          procesamiento.resultado == null) {
        _marcado = null;
        return ResultadoFiltro.fallo;
      }
      if (!_cerrado) {
        _aplicados[(filtro: filtro, nivel: nivel?.valor)] = procesamiento;
        _mostrar(filtro, nivel, procesamiento);
      }
      return ResultadoFiltro.aplicado;
    } on FalloApi catch (e) {
      _marcado = null;
      return ResultadoFiltro.deFallo(e);
    } catch (_) {
      _marcado = null;
      return ResultadoFiltro.fallo;
    } finally {
      _aplicando = null;
      _aplicandoNivel = null;
      _avisar();
    }
  }

  /// Pide [filtro] con [nivel] al servidor. Con un procesamiento ya aplicado
  /// envía su id; si el servidor ya no lo encuentra (404), lo guardado no sirve
  /// de origen: se descarta y se vuelve a subir la foto, una sola vez.
  Future<Procesamiento> _pedir(Filtro filtro, NivelFiltro? nivel) async {
    final origen = _aplicados.values.firstOrNull;
    if (origen == null) {
      return _procesamientos.aplicar(
        ruta: _original,
        filtro: filtro,
        nivel: nivel,
      );
    }
    try {
      return await _procesamientos.aplicar(
        originalDe: origen.id,
        filtro: filtro,
        nivel: nivel,
      );
    } on FalloApi catch (e) {
      if (e.estado != 404) rethrow;
      _aplicados.clear();
      return _procesamientos.aplicar(
        ruta: _original,
        filtro: filtro,
        nivel: nivel,
      );
    }
  }

  void _mostrar(
    Filtro filtro,
    NivelFiltro? nivel,
    Procesamiento procesamiento,
  ) {
    _marcado = nivel;
    _nivelFoto = nivel;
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
