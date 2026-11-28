import 'package:upsglam_movil/componentes/app_alerta.dart';

/// Respuesta de error del backend ya convertida: la decisión sale del código
/// HTTP, de `codigo` y de `campo`, nunca del texto del mensaje.
class FalloApi implements Exception {
  const FalloApi({this.estado, this.codigo, this.campo, this.alerta});

  /// Código HTTP; nulo si no hubo respuesta.
  final int? estado;

  /// `codigo` estable del cuerpo del error, por ejemplo `campo_invalido`.
  final String? codigo;

  /// Dato de la petición que causó el error; se muestra bajo ese campo.
  final String? campo;

  /// Alerta que corresponde al error; nula si no la tiene.
  final TipoAlerta? alerta;

  bool get sinConexion => alerta == TipoAlerta.sinConexion;
  bool get archivoNoValido => alerta == TipoAlerta.archivoNoValido;
  bool get fotoMuyGrande => alerta == TipoAlerta.fotoMuyGrande;
  bool get servidorOcupado => alerta == TipoAlerta.servidorOcupado;
  bool get filtrosNoDisponibles => alerta == TipoAlerta.filtrosNoDisponibles;

  @override
  String toString() => 'FalloApi($estado, $codigo, $campo, $alerta)';
}
