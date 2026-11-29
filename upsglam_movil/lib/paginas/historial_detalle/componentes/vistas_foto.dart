import 'package:flutter/material.dart';

import 'package:upsglam_movil/tema/app_theme.dart';

/// Las vistas de la foto que se deslizan de izquierda a derecha: la foto y su
/// ficha técnica. Tienen límite en los dos extremos (no vuelven al inicio) y
/// unos puntos cuadrados debajo marcan en cuál se está.
class VistasFoto extends StatefulWidget {
  const VistasFoto({super.key, required this.foto, required this.ficha});

  /// La primera vista.
  final Widget foto;

  /// Las vistas de la ficha para el área que tiene cada una. Cuántas son
  /// depende del alto: se reparten según lo que cabe.
  final List<Widget> Function(BuildContext context, Size area) ficha;

  @override
  State<VistasFoto> createState() => _VistasFotoState();
}

class _VistasFotoState extends State<VistasFoto> {
  final _control = PageController();
  int _vista = 0;

  @override
  void dispose() {
    _control.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, area) {
      final vistas = [widget.foto, ...widget.ficha(context, area.biggest)];
      return _construir(vistas);
    },
  );

  Widget _construir(List<Widget> vistas) {
    final cuantas = vistas.length;
    final actual = _vista.clamp(0, cuantas - 1);
    final colorGris = AppConsola.calculado;
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView(
          controller: _control,
          physics: const ClampingScrollPhysics(),
          onPageChanged: (i) => setState(() => _vista = i),
          children: vistas,
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: AppConsola.puntoAbajo,
          child: Semantics(
            label: 'Vista ${actual + 1} de $cuantas',
            excludeSemantics: true,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < cuantas; i++) ...[
                  if (i > 0) const SizedBox(width: AppConsola.puntoSeparacion),
                  SizedBox.square(
                    key: ValueKey('punto-$i'),
                    dimension: AppConsola.punto,
                    child: ColoredBox(
                      color: i == actual ? AppConsola.destaque : colorGris,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
