import 'package:flutter/material.dart';

import 'package:upsglam_movil/modelos/nivel_filtro.dart';
import 'package:upsglam_movil/tema/app_theme.dart';

/// Fila de miniaturas de ejemplo con los niveles de un filtro. Tocar una
/// miniatura aplica ese nivel. Con tres niveles caben todos en la fila; con
/// cinco la fila se desliza y se detiene en cada miniatura, de modo que se
/// ven tres y asoma la cuarta.
class FilaNiveles extends StatelessWidget {
  const FilaNiveles({
    super.key,
    required this.niveles,
    required this.alElegir,
    this.marcado,
    this.aplicando,
  });

  final List<NivelFiltro> niveles;

  /// El nivel marcado: el que se aplicó al tocarlo. Ninguno al abrir el filtro.
  final NivelFiltro? marcado;

  /// El nivel que el servidor está aplicando. Mientras haya uno, las demás
  /// miniaturas quedan atenuadas y no responden al toque.
  final NivelFiltro? aplicando;

  final ValueChanged<NivelFiltro> alElegir;

  @override
  Widget build(BuildContext context) {
    final cinco = niveles.length > 3;
    final ancho = cinco ? AppMedida.nivelCincoAncho : AppMedida.nivelAncho;
    final alto = cinco ? AppMedida.nivelCincoAlto : AppMedida.nivelAlto;
    final miniaturas = [
      for (final nivel in niveles)
        _MiniaturaNivel(
          nivel: nivel,
          ancho: ancho,
          alto: alto,
          marcada: nivel == (aplicando ?? marcado),
          bloqueada: aplicando != null && nivel != aplicando,
          alPulsar: () => alElegir(nivel),
        ),
    ];
    if (!cinco) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppEspacio.base),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: miniaturas,
        ),
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: _EncajeEnMiniatura(paso: ancho + AppEspacio.m),
      padding: const EdgeInsets.symmetric(horizontal: AppEspacio.base),
      child: Row(
        children: [
          for (final (i, miniatura) in miniaturas.indexed) ...[
            if (i > 0) const SizedBox(width: AppEspacio.m),
            miniatura,
          ],
        ],
      ),
    );
  }
}

class _MiniaturaNivel extends StatelessWidget {
  const _MiniaturaNivel({
    required this.nivel,
    required this.ancho,
    required this.alto,
    required this.marcada,
    required this.bloqueada,
    required this.alPulsar,
  });

  final NivelFiltro nivel;
  final double ancho;
  final double alto;
  final bool marcada;
  final bool bloqueada;
  final VoidCallback alPulsar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final amarillo = tema.colorScheme.primary;
    return Semantics(
      button: true,
      selected: marcada,
      enabled: !bloqueada,
      label: nivel.descripcion,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: bloqueada ? null : alPulsar,
        child: Opacity(
          opacity: bloqueada ? AppMedida.opacidadBloqueada : 1,
          child: SizedBox(
            width: ancho,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: ancho,
                  height: alto,
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      border: marcada
                          ? Border.all(
                              color: amarillo,
                              width: AppMedida.bordeNivel,
                            )
                          : null,
                    ),
                    // Las miniaturas son fotos: siempre con las esquinas rectas.
                    child: Image.asset(
                      nivel.muestra,
                      width: ancho,
                      height: alto,
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
                const SizedBox(height: AppEspacio.xs),
                ExcludeSemantics(
                  child: Text(
                    nivel.nombre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tema.textTheme.labelSmall?.copyWith(
                      color: marcada ? amarillo : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Detiene el desplazamiento en el inicio de una miniatura, como una página.
class _EncajeEnMiniatura extends ScrollPhysics {
  const _EncajeEnMiniatura({required this.paso, super.parent});

  /// Lo que mide una miniatura con su separación.
  final double paso;

  @override
  _EncajeEnMiniatura applyTo(ScrollPhysics? ancestor) =>
      _EncajeEnMiniatura(paso: paso, parent: buildParent(ancestor));

  double _destino(ScrollMetrics posicion, double velocidad) {
    var indice = posicion.pixels / paso;
    final tolerancia = toleranceFor(posicion).velocity;
    if (velocidad < -tolerancia) {
      indice -= 0.5;
    } else if (velocidad > tolerancia) {
      indice += 0.5;
    }
    return (indice.roundToDouble() * paso).clamp(
      posicion.minScrollExtent,
      posicion.maxScrollExtent,
    );
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics posicion,
    double velocidad,
  ) {
    // Fuera de los extremos se deja el rebote normal.
    if ((velocidad <= 0 && posicion.pixels <= posicion.minScrollExtent) ||
        (velocidad >= 0 && posicion.pixels >= posicion.maxScrollExtent)) {
      return super.createBallisticSimulation(posicion, velocidad);
    }
    final destino = _destino(posicion, velocidad);
    if (destino == posicion.pixels) return null;
    return ScrollSpringSimulation(
      spring,
      posicion.pixels,
      destino,
      velocidad,
      tolerance: toleranceFor(posicion),
    );
  }

  @override
  bool get allowImplicitScrolling => false;
}
