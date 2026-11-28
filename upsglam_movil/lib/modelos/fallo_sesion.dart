enum TipoFalloSesion {
  credencialesIncorrectas,
  correoExistente,
  usuarioOcupado,

  /// Supabase rechazó los datos al crear la cuenta (usuario repetido o dato
  /// ausente); no distingue la causa.
  datosRechazados,
  sinConexion,
  otro,
}

/// Fallo al iniciar sesión, crear la cuenta o cerrar la sesión.
class FalloSesion implements Exception {
  const FalloSesion(this.tipo);

  final TipoFalloSesion tipo;

  @override
  String toString() => 'FalloSesion(${tipo.name})';
}
