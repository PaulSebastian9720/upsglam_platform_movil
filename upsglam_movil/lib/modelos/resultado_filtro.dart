import 'package:upsglam_movil/modelos/fallo_api.dart';

/// Cómo terminó el intento de aplicar un filtro.
enum ResultadoFiltro {
  aplicado,

  /// El servidor no reconoce la foto como JPG, PNG ni WEBP.
  archivoNoValido,
  fotoMuyGrande,

  /// La foto es demasiado pequeña para el filtro.
  fotoMuyPequena,

  /// El servicio de filtros está lleno; se puede intentar en unos segundos.
  servidorOcupado,
  filtrosNoDisponibles,
  sinConexion,

  /// El servidor ya está aplicando ese mismo filtro a esa foto.
  enCurso,
  fallo;

  /// El motivo por el que el servidor no aplicó el filtro. La decisión sale
  /// del código HTTP y de `codigo`, nunca del texto del error.
  factory ResultadoFiltro.deFallo(FalloApi e) {
    if (e.sinConexion) return sinConexion;
    if (e.archivoNoValido) return archivoNoValido;
    if (e.fotoMuyGrande) return fotoMuyGrande;
    if (e.codigo == 'imagen_muy_pequena') return fotoMuyPequena;
    if (e.servidorOcupado) return servidorOcupado;
    if (e.filtrosNoDisponibles) return filtrosNoDisponibles;
    if (e.estado == 409 && e.codigo == 'procesamiento_en_curso') {
      return enCurso;
    }
    return fallo;
  }
}
