import 'dart:async';

import 'package:upsglam_movil/modelos/evento_tiempo_real.dart';
import 'package:upsglam_movil/servicios/eventos_service.dart';

/// Servicio de eventos de pruebas: no abre ninguna conexión, y las pruebas
/// emiten los eventos a mano.
class EventosServiceFalso implements EventosService {
  final _eventos = StreamController<EventoTiempoReal>.broadcast();
  final _reconectado = StreamController<void>.broadcast();

  @override
  Stream<EventoTiempoReal> get eventos => _eventos.stream;

  @override
  Stream<void> get reconectado => _reconectado.stream;

  void emitir(EventoTiempoReal evento) => _eventos.add(evento);

  void reconectar() => _reconectado.add(null);

  @override
  bool get activo => false;

  @override
  Duration get silencio => Duration.zero;

  @override
  void vincular() {}

  @override
  void iniciar() {}

  @override
  void detener() {}

  @override
  Future<void> dispose() async {}
}
