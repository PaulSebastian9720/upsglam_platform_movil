import 'package:upsglam_movil/modelos/estado_me_gusta.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';

/// Los contadores de una publicación que cambiaron, ya sea por un me gusta de
/// esta cuenta confirmado por el servidor o por un evento en tiempo real. Un
/// campo nulo no cambió: el evento de me gusta no dice si el me gusta es mío.
class CambioPublicacion {
  const CambioPublicacion({
    required this.publicacionId,
    this.meGusta,
    this.meGustaMio,
    this.comentarios,
  });

  factory CambioPublicacion.deEstado(EstadoMeGusta estado) => CambioPublicacion(
    publicacionId: estado.publicacionId,
    meGusta: estado.meGusta,
    meGustaMio: estado.meGustaMio,
  );

  final String publicacionId;
  final int? meGusta;
  final bool? meGustaMio;
  final int? comentarios;

  /// La publicación con lo que cambió; lo demás queda como estaba.
  Publicacion aplicar(Publicacion publicacion) => publicacion.copyWith(
    meGusta: meGusta,
    meGustaMio: meGustaMio,
    comentarios: comentarios,
  );

  /// Este cambio con [nuevo] encima: lo que [nuevo] trae reemplaza a lo
  /// anterior y lo demás se conserva.
  CambioPublicacion mezclar(CambioPublicacion nuevo) => CambioPublicacion(
    publicacionId: publicacionId,
    meGusta: nuevo.meGusta ?? meGusta,
    meGustaMio: nuevo.meGustaMio ?? meGustaMio,
    comentarios: nuevo.comentarios ?? comentarios,
  );
}
