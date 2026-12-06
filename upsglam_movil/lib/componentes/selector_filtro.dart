import 'package:flutter/material.dart';

import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/tema/app_theme.dart';
import 'package:upsglam_movil/componentes/rueda_filtro.dart';

/// Fila de ruedas con todos los filtros; "Original" va primero. El filtro que
/// se está aplicando muestra el anillo de espera y las demás ruedas quedan
/// bloqueadas y atenuadas hasta que termine.
class SelectorFiltro extends StatelessWidget {
  const SelectorFiltro({
    super.key,
    required this.elegido,
    required this.alElegir,
    this.cargando,
  });

  final Filtro elegido;
  final ValueChanged<Filtro> alElegir;

  /// El filtro que el servidor está aplicando, si hay uno.
  final Filtro? cargando;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: AppEspacio.s),
    child: Row(
      children: [
        for (final filtro in Filtro.values.where((f) => f.seleccionable))
          RuedaFiltro(
            filtro: filtro,
            seleccionada: filtro == elegido,
            cargando: filtro == cargando,
            bloqueada: cargando != null && filtro != cargando,
            alPulsar: () => alElegir(filtro),
          ),
      ],
    ),
  );
}
