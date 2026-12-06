enum Filtro {
  original('Original', 'normal'),
  ups('UPS', 'ups'),
  nitidez('Nitidez', 'nitidez'),
  media('Media', 'media'),
  laplaciano('Laplaciano', 'laplaciano'),
  cromatica('Cromática', 'cromatica'),
  relieve('Relieve', 'relieve'),

  /// Retirado del servidor (docs/backend/servicio-gpu/filtros.md §1): ya no se
  /// ofrece en Editar, pero sigue aquí para mostrar correctamente las fotos y
  /// publicaciones de antes de que se retirara.
  sobel('Sobel', 'sobel', seleccionable: false);

  const Filtro(this.nombre, this._muestra, {this.seleccionable = true});

  final String nombre;
  final String _muestra;

  /// Falso en un filtro retirado: no aparece en la rueda de Editar, pero se
  /// sigue reconociendo al leer una foto o una publicación ya existente.
  final bool seleccionable;

  String get muestra => 'assets/imagenes/filtros/$_muestra.webp';

  /// Nombre con el que el backend conoce el filtro (`media`, `ups`...). El
  /// original no es un filtro del servidor: es la foto sin procesar.
  String? get codigo => this == original ? null : name;

  /// El filtro que el backend llama [codigo], o nulo si no lo conoce.
  static Filtro? desdeCodigo(String codigo) {
    for (final filtro in values) {
      if (filtro != original && filtro.name == codigo) return filtro;
    }
    return null;
  }
}
