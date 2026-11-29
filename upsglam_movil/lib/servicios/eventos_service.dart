import 'dart:async';
import 'dart:math' as math;

import 'package:upsglam_movil/modelos/evento_tiempo_real.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';
import 'package:upsglam_movil/servicios/sesion/sesion_service.dart';

/// Mantiene abierta la conexión de eventos en tiempo real (`GET /eventos`,
/// Server-Sent Events) mientras hay sesión, y entrega cada evento ya
/// interpretado.
///
/// - La conexión se abre al iniciar sesión y se cierra al cerrarla, incluso
///   cuando la sesión se cierra porque el token ya no se pudo renovar.
/// - Si la conexión se cierra o falla, reconecta con una espera creciente
///   (1, 2, 4, 8, 16 y 30 segundos como máximo) que vuelve a empezar cuando
///   la conexión se establece. Cada reconexión usa un token vigente.
/// - El servidor no reenvía lo ocurrido mientras no hubo conexión: por eso
///   [reconectado] avisa cada vez que se vuelve a conectar tras un corte, y
///   quien muestra datos debe volver a pedirlos.
class EventosService {
  EventosService(
    this._api,
    this._sesion, {
    Duration Function(int fallos)? espera,
    this.silencio = const Duration(seconds: 70),
  }) : _espera = espera ?? esperaCreciente;

  static const _ruta = '/eventos';

  final ApiService _api;
  final SesionService _sesion;
  final Duration Function(int fallos) _espera;

  /// El servidor envía un comentario de mantenimiento cada 25 segundos. Si no
  /// llega nada durante este tiempo, la conexión se da por perdida (una red
  /// que se cayó sin cerrar el socket) y se vuelve a abrir.
  final Duration silencio;

  /// La espera antes de reconectar tras [fallos] intentos seguidos sin
  /// conexión: 1, 2, 4, 8 y 16 segundos, y después 30.
  static Duration esperaCreciente(int fallos) =>
      Duration(seconds: math.min(30, 1 << math.min(fallos, 5)));

  final _eventos = StreamController<EventoTiempoReal>.broadcast();
  final _reconectado = StreamController<void>.broadcast();

  StreamSubscription<bool>? _cambiosSesion;
  bool _activo = false;

  /// Cambia al iniciar y al detener; un ciclo de reconexión que ya no es el
  /// vigente termina sin tocar nada.
  int _generacion = 0;

  StreamSubscription<String>? _lectura;
  Completer<void>? _fin;
  Completer<void>? _pausa;
  Timer? _temporizadorPausa;
  Timer? _vigilante;

  /// Los eventos que llegan mientras la conexión está abierta.
  Stream<EventoTiempoReal> get eventos => _eventos.stream;

  /// Avisa cuando la conexión se restablece después de un corte: lo ocurrido
  /// entretanto no se reenvía.
  Stream<void> get reconectado => _reconectado.stream;

  /// Verdadero mientras se mantiene la conexión, aunque en ese momento esté
  /// esperando para reconectar.
  bool get activo => _activo;

  /// Abre la conexión si ya hay sesión y la abre o cierra cada vez que la
  /// sesión cambia.
  void vincular() {
    _cambiosSesion ??= _sesion.cambios.listen(
      (haySesion) => haySesion ? iniciar() : detener(),
    );
    if (_sesion.haySesion) iniciar();
  }

  void iniciar() {
    if (_activo) return;
    _activo = true;
    unawaited(_mantener(++_generacion));
  }

  /// Cierra la conexión y deja de reconectar.
  void detener() {
    _activo = false;
    _generacion++;
    _cortarConexion();
    _temporizadorPausa?.cancel();
    final pausa = _pausa;
    if (pausa != null && !pausa.isCompleted) pausa.complete();
  }

  Future<void> dispose() async {
    detener();
    await _cambiosSesion?.cancel();
    await _eventos.close();
    await _reconectado.close();
  }

  Future<void> _mantener(int generacion) async {
    var fallos = 0;
    var cortado = false;
    while (generacion == _generacion) {
      var conectado = false;
      StreamSubscription<String>? lectura;
      try {
        final lineas = await _api.abrirEventos(_ruta);
        if (generacion != _generacion) {
          unawaited(lineas.listen(null).cancel());
          break;
        }
        final fin = _fin = Completer<void>();
        void cerrar() {
          if (!fin.isCompleted) fin.complete();
        }

        final analizador = _AnalizadorSse(
          alComentario: (comentario) {
            if (comentario.trim() != 'conectado') return;
            conectado = true;
            if (cortado) {
              cortado = false;
              _reconectado.add(null);
            }
          },
          alEvento: (tipo, datos) {
            try {
              final evento = EventoTiempoReal.deSse(tipo, datos);
              if (evento != null) _eventos.add(evento);
            } on FormatException {
              // Un evento mal formado se ignora; los demás siguen llegando.
            }
          },
        );
        lectura = _lectura = lineas.listen(
          (linea) {
            _vigilar();
            analizador.agregar(linea);
          },
          onDone: cerrar,
          onError: (_) => cerrar(),
          cancelOnError: true,
        );
        _vigilar();
        await fin.future;
      } on FalloApi catch (e) {
        // Un 401 que no se pudo renovar cierra la sesión: no hay nada que
        // reconectar.
        if (e.estado == 401) {
          if (generacion == _generacion) _activo = false;
          break;
        }
      } catch (_) {
        // Cualquier otro fallo de la red se trata como un corte.
      } finally {
        unawaited(lectura?.cancel());
        if (identical(_lectura, lectura)) _lectura = null;
        if (generacion == _generacion) _vigilante?.cancel();
      }
      if (generacion != _generacion) break;
      cortado = true;
      if (conectado) fallos = 0;
      await _esperar(_espera(fallos));
      fallos++;
    }
  }

  /// Reinicia el plazo de silencio; cuando se cumple, cierra la conexión.
  void _vigilar() {
    _vigilante?.cancel();
    _vigilante = Timer(silencio, _cortarConexion);
  }

  void _cortarConexion() {
    _vigilante?.cancel();
    unawaited(_lectura?.cancel());
    _lectura = null;
    final fin = _fin;
    if (fin != null && !fin.isCompleted) fin.complete();
  }

  Future<void> _esperar(Duration duracion) {
    final pausa = _pausa = Completer<void>();
    _temporizadorPausa = Timer(duracion, () {
      if (!pausa.isCompleted) pausa.complete();
    });
    return pausa.future;
  }
}

/// Reúne las líneas de un flujo SSE en eventos: `event:` fija el tipo,
/// `data:` agrega una línea de datos y una línea vacía cierra el evento. Las
/// líneas que empiezan por `:` son comentarios (`: conectado` al abrir y
/// `: mantenimiento` cada 25 segundos).
class _AnalizadorSse {
  _AnalizadorSse({required this.alComentario, required this.alEvento});

  final void Function(String comentario) alComentario;
  final void Function(String tipo, String datos) alEvento;

  String? _tipo;
  final _datos = <String>[];

  void agregar(String linea) {
    if (linea.isEmpty) {
      if (_datos.isNotEmpty) alEvento(_tipo ?? 'message', _datos.join('\n'));
      _tipo = null;
      _datos.clear();
      return;
    }
    if (linea.startsWith(':')) {
      alComentario(linea.substring(1));
      return;
    }
    final separador = linea.indexOf(':');
    final campo = separador < 0 ? linea : linea.substring(0, separador);
    var valor = separador < 0 ? '' : linea.substring(separador + 1);
    if (valor.startsWith(' ')) valor = valor.substring(1);
    switch (campo) {
      case 'event':
        _tipo = valor;
      case 'data':
        _datos.add(valor);
    }
  }
}
