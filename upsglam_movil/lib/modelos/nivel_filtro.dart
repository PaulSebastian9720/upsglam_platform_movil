import 'package:upsglam_movil/modelos/filtro.dart';

/// Una variante de un filtro que la persona elige por su nombre. La pantalla
/// solo muestra [nombre]; al servidor viaja [valor].
class NivelFiltro {
  const NivelFiltro._(this.filtro, this.clave, this.nombre, this.valor);

  /// Filtro al que pertenece el nivel.
  final Filtro filtro;

  /// Identificador estable del nivel dentro del filtro; nombra su miniatura.
  final String clave;

  /// Palabra que se muestra: Mínimo, Bajo, Medio, Fuerte, Máximo, Horizontal...
  final String nombre;

  /// Valor del parámetro tal como se envía al servidor.
  final String valor;

  /// Miniatura de ejemplo del nivel, en la carpeta de assets de los niveles.
  /// Media comparte las que ya tiene en la carpeta de los filtros.
  String get muestra => filtro == Filtro.media
      ? 'assets/imagenes/filtros/media_$clave.webp'
      : 'assets/imagenes/niveles/${filtro.name}_$clave.webp';

  /// Texto para lectores de pantalla.
  String get descripcion => '${filtro.nombre}, nivel $nombre';

  @override
  String toString() => '${filtro.name}:$valor';

  // Los cinco niveles de intensidad comparten nombres y claves.
  static const _intensidad = ['minimo', 'bajo', 'medio', 'fuerte', 'maximo'];
  static const _nombres = ['Mínimo', 'Bajo', 'Medio', 'Fuerte', 'Máximo'];

  static List<NivelFiltro> _cinco(Filtro filtro, List<String> valores) => [
    for (var i = 0; i < 5; i++)
      NivelFiltro._(filtro, _intensidad[i], _nombres[i], valores[i]),
  ];

  /// Nitidez y Relieve: intensidad de 0 a 2.
  static final _deCeroADos = ['0.25', '0.5', '1', '1.5', '2'];

  /// Un solo mapa de palabra a valor por filtro, compartido por Editar y por
  /// la ficha técnica. Los filtros que no están no tienen niveles.
  static final Map<Filtro, List<NivelFiltro>> _porFiltro = {
    Filtro.nitidez: _cinco(Filtro.nitidez, _deCeroADos),
    Filtro.relieve: _cinco(Filtro.relieve, _deCeroADos),
    Filtro.laplaciano: _cinco(Filtro.laplaciano, ['3', '4', '6', '8', '10']),
    Filtro.media: [
      const NivelFiltro._(Filtro.media, 'bajo', 'Bajo', 'bajo'),
      const NivelFiltro._(Filtro.media, 'medio', 'Medio', 'medio'),
      const NivelFiltro._(Filtro.media, 'fuerte', 'Fuerte', 'fuerte'),
    ],
    Filtro.cromatica: [
      const NivelFiltro._(
        Filtro.cromatica,
        'vertical',
        'Vertical',
        'vertical',
      ),
      const NivelFiltro._(
        Filtro.cromatica,
        'horizontal',
        'Horizontal',
        'horizontal',
      ),
      const NivelFiltro._(Filtro.cromatica, 'extremo', 'Extremo', 'extremo'),
    ],
    // Retirado (docs/backend/servicio-gpu/filtros.md §1): se mantiene solo
    // para mostrar correctamente la variante de una foto o publicación de
    // antes de que se retirara; no aparece en la rueda de Editar.
    Filtro.sobel: [
      const NivelFiltro._(
        Filtro.sobel,
        'horizontal',
        'Horizontal',
        'horizontal',
      ),
      const NivelFiltro._(Filtro.sobel, 'vertical', 'Vertical', 'vertical'),
      const NivelFiltro._(Filtro.sobel, 'ambas', 'Ambas', 'ambas'),
    ],
  };

  /// Niveles de [filtro], en el orden en que se muestran. Vacío si el filtro
  /// no tiene niveles.
  static List<NivelFiltro> deFiltro(Filtro filtro) =>
      _porFiltro[filtro] ?? const [];

  /// Nombre del parámetro que envía [filtro], o nulo si no tiene niveles.
  static String? parametroDe(Filtro filtro) => switch (filtro) {
    Filtro.nitidez || Filtro.relieve || Filtro.laplaciano => 'intensidad',
    Filtro.media => 'nivel',
    Filtro.cromatica => 'variante',
    Filtro.sobel => 'direccion',
    _ => null,
  };

  /// El nivel de [filtro] que corresponde a los `parametros` de un
  /// procesamiento, o nulo si el valor no es uno de los niveles (por ejemplo,
  /// un procesamiento hecho con valores por defecto de otra versión).
  static NivelFiltro? deParametros(
    Filtro filtro,
    Map<String, Object?> parametros,
  ) {
    final nombre = parametroDe(filtro);
    if (nombre == null) return null;
    final recibido = parametros[nombre];
    if (recibido == null) return null;
    final numero = recibido is num ? recibido : num.tryParse('$recibido');
    for (final nivel in deFiltro(filtro)) {
      final propio = num.tryParse(nivel.valor);
      if (propio != null && numero != null) {
        if (propio == numero) return nivel;
      } else if (nivel.valor == '$recibido') {
        return nivel;
      }
    }
    return null;
  }
}

/// Los niveles de un filtro y el parámetro que los recibe.
extension NivelesDeFiltro on Filtro {
  /// Niveles que se pueden elegir, vacío si el filtro no tiene.
  List<NivelFiltro> get niveles => NivelFiltro.deFiltro(this);

  /// Nombre del parámetro del servidor que fija el nivel.
  String? get parametro => NivelFiltro.parametroDe(this);
}
