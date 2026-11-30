import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show RefreshIndicatorMode;
import 'package:flutter/material.dart';

import 'package:upsglam_movil/tema/app_theme.dart';

/// Lo que se ve entre el encabezado y la lista de Inicio mientras se jala
/// hacia abajo y mientras se recarga: un círculo con un aro y un arco que
/// gira. Ocupa el espacio que baja la lista ([AppMedida.recargaEspacio]).
///
/// Es el contenido de `CupertinoSliverRefreshControl.builder`: [modo] y
/// [jalado] son los que entrega ese control.
class IndicadorRecarga extends StatelessWidget {
  const IndicadorRecarga({super.key, required this.modo, required this.jalado});

  final RefreshIndicatorMode modo;

  /// Cuánto se ha jalado la lista, en dp.
  final double jalado;

  @override
  Widget build(BuildContext context) {
    // Al jalar, el círculo crece hasta su tamaño y no gira; desde que el
    // jalón alcanza el disparo gira hasta que la lista termina de recargar.
    final girando =
        modo == RefreshIndicatorMode.armed ||
        modo == RefreshIndicatorMode.refresh ||
        modo == RefreshIndicatorMode.done;
    final avance = girando
        ? 1.0
        : (jalado / AppMedida.recargaEspacio).clamp(0.0, 1.0);
    return Center(
      child: OverflowBox(
        maxHeight: AppMedida.recargaCirculo,
        child: Transform.scale(
          scale: avance,
          child: _Circulo(girando: girando),
        ),
      ),
    );
  }
}

class _Circulo extends StatefulWidget {
  const _Circulo({required this.girando});

  final bool girando;

  @override
  State<_Circulo> createState() => _CirculoState();
}

class _CirculoState extends State<_Circulo>
    with SingleTickerProviderStateMixin {
  late final _vuelta = AnimationController(
    vsync: this,
    duration: AppDuracion.vueltaRecarga,
  );

  @override
  void initState() {
    super.initState();
    _ajustar();
  }

  @override
  void didUpdateWidget(_Circulo anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.girando != widget.girando) _ajustar();
  }

  void _ajustar() {
    if (widget.girando) {
      _vuelta.repeat();
    } else {
      _vuelta.stop();
    }
  }

  @override
  void dispose() {
    _vuelta.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      label: 'Recargando Inicio',
      child: ExcludeSemantics(
        child: Container(
          width: AppMedida.recargaCirculo,
          height: AppMedida.recargaCirculo,
          decoration: BoxDecoration(
            color: esquema.surfaceContainerHighest,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: RotationTransition(
            turns: _vuelta,
            child: CustomPaint(
              size: const Size.square(AppMedida.recargaGiro),
              painter: _PintorGiro(aro: esquema.outline, arco: esquema.primary),
            ),
          ),
        ),
      ),
    );
  }
}

/// Un aro entero y, encima, un cuarto de vuelta con la punta redonda.
class _PintorGiro extends CustomPainter {
  const _PintorGiro({required this.aro, required this.arco});

  final Color aro;
  final Color arco;

  @override
  void paint(Canvas canvas, Size size) {
    const grosor = AppMedida.recargaGrosor;
    final centro = size.center(Offset.zero);
    final radio = (size.shortestSide - 2 * grosor) / 2; // el aro cabe entero
    final pintura = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(centro, radio, pintura..color = aro);
    canvas.drawArc(
      Rect.fromCircle(center: centro, radius: radio),
      -math.pi / 2,
      math.pi / 2,
      false,
      pintura..color = arco,
    );
  }

  @override
  bool shouldRepaint(_PintorGiro anterior) =>
      anterior.aro != aro || anterior.arco != arco;
}
