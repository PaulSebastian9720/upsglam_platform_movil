import 'package:flutter/material.dart';

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/modelos/resultado_filtro.dart';

/// Avisa por qué un filtro no se aplicó, con la alerta que corresponde al
/// motivo o, si no tiene alerta definida, con un mensaje breve sin botones.
/// Devuelve verdadero si la persona eligió la acción de la alerta
/// (Reintentar o Elegir otra); los avisos breves devuelven falso.
Future<bool> avisarFiltroFallido(
  BuildContext context,
  ResultadoFiltro resultado,
) async {
  final alerta = switch (resultado) {
    ResultadoFiltro.archivoNoValido => TipoAlerta.archivoNoValido,
    ResultadoFiltro.fotoMuyGrande => TipoAlerta.fotoMuyGrande,
    ResultadoFiltro.servidorOcupado => TipoAlerta.servidorOcupado,
    ResultadoFiltro.filtrosNoDisponibles => TipoAlerta.filtrosNoDisponibles,
    ResultadoFiltro.sinConexion => TipoAlerta.sinConexion,
    _ => null,
  };
  if (alerta != null) return AppAlerta.mostrar(context, alerta);
  final mensaje = switch (resultado) {
    ResultadoFiltro.fotoMuyPequena => 'La foto es muy pequeña para este filtro',
    ResultadoFiltro.enCurso =>
      'Este filtro ya se está aplicando. Inténtalo en unos segundos',
    ResultadoFiltro.fallo => 'No se pudo aplicar el filtro',
    _ => null,
  };
  if (mensaje != null) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(mensaje)));
  }
  return false;
}
