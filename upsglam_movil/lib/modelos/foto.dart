import 'package:upsglam_movil/modelos/filtro.dart';

/// Foto tomada o elegida, con el filtro que se aplicará después.
///
/// Cuando el servidor ya aplicó el filtro, [ruta] es la dirección del
/// resultado y [procesamientoId] identifica ese procesamiento.
class Foto {
  const Foto({
    required this.ruta,
    this.filtro = Filtro.original,
    this.procesamientoId,
  });

  final String ruta;
  final Filtro filtro;

  /// Procesamiento del que sale [ruta]; nulo si es la foto sin procesar.
  final String? procesamientoId;

  Foto conFiltro(Filtro filtro) => Foto(ruta: ruta, filtro: filtro);
}
