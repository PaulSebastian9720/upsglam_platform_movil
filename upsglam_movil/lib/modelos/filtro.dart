enum Filtro {
  original('Original', 'normal'),
  ups('UPS', 'ups'),
  nitidez('Nitidez', 'nitidez'),
  media('Media', 'media'),
  laplaciano('Laplaciano', 'laplaciano'),
  sobel('Sobel', 'sobel'),
  relieve('Relieve', 'relieve');

  const Filtro(this.nombre, this._muestra);

  final String nombre;
  final String _muestra;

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
