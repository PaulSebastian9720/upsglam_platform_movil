import 'package:flutter/material.dart';

import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/tema/app_theme.dart';

class RuedaFiltro extends StatelessWidget {
  const RuedaFiltro({
    super.key,
    required this.filtro,
    required this.seleccionada,
    required this.alPulsar,
    this.cargando = false,
    this.bloqueada = false,
  });

  final Filtro filtro;
  final bool seleccionada;
  final VoidCallback alPulsar;

  /// El servidor está aplicando este filtro: la foto se oscurece y gira un
  /// anillo encima.
  final bool cargando;

  /// Otro filtro se está aplicando: la rueda se atenúa y no responde al toque.
  final bool bloqueada;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final color = seleccionada ? tema.colorScheme.primary : null;
    return Semantics(
      button: true,
      selected: seleccionada,
      enabled: !bloqueada,
      label: cargando ? 'Aplicando ${filtro.nombre}' : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: bloqueada ? null : alPulsar,
        child: Opacity(
          opacity: bloqueada ? AppMedida.opacidadBloqueada : 1,
          child: SizedBox(
            width: AppMedida.rueda + AppEspacio.base,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: AppMedida.rueda,
                  height: AppMedida.rueda,
                  padding: const EdgeInsets.all(AppMedida.bordeRueda),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color ?? tema.scaffoldBackgroundColor,
                  ),
                  child: ClipOval(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          filtro.muestra,
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                        ),
                        if (cargando) ...[
                          ColoredBox(
                            color: tema.scaffoldBackgroundColor.withValues(
                              alpha: 0.55,
                            ),
                          ),
                          Center(
                            child: SizedBox.square(
                              dimension: AppMedida.icono,
                              child: CircularProgressIndicator(
                                strokeWidth: AppMedida.bordeRueda,
                                backgroundColor: tema.colorScheme.outline,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppEspacio.xs),
                Text(
                  filtro.nombre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tema.textTheme.labelSmall?.copyWith(color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
