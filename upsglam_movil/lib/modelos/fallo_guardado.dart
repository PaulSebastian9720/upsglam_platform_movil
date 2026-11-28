/// No se pudo guardar una foto en la galería del teléfono.
class FalloGuardado implements Exception {
  const FalloGuardado({this.sinPermiso = false});

  /// La persona no dio acceso a la galería.
  final bool sinPermiso;

  @override
  String toString() => 'FalloGuardado(sinPermiso: $sinPermiso)';
}
