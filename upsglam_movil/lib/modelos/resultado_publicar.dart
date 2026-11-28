import 'package:upsglam_movil/modelos/fallo_api.dart';

/// Cómo terminó el intento de publicar una foto.
enum ResultadoPublicar {
  publicada,

  /// No hubo conexión: se puede reintentar con la misma foto y el mismo texto.
  sinConexion,

  /// El procesamiento de esa foto ya tiene una publicación.
  yaPublicada,

  /// La foto no tiene procesamiento (es el original sin filtro) o el servidor
  /// no la acepta.
  fallo;

  static ResultadoPublicar deFallo(FalloApi fallo) {
    if (fallo.sinConexion) return sinConexion;
    if (fallo.codigo == 'ya_publicado') return yaPublicada;
    return ResultadoPublicar.fallo;
  }
}
