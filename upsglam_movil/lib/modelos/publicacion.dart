import 'package:upsglam_movil/modelos/autor.dart';
import 'package:upsglam_movil/modelos/filtro.dart';

class Publicacion {
  const Publicacion({
    required this.id,
    required this.autor,
    required this.imagen,
    required this.filtro,
    required this.creada,
    this.imagenClave,
    this.texto = '',
    this.meGusta = 0,
    this.meGustaMio = false,
    this.comentarios = 0,
    this.privada = false,
  });

  final String id;
  final Autor autor;

  /// Dirección firmada de la foto ya filtrada; cambia en cada consulta.
  final String imagen;

  /// Ruta estable de la foto en el servidor: no cambia entre consultas y
  /// sirve de clave de caché de [imagen].
  final String? imagenClave;
  final Filtro filtro;
  final DateTime creada;
  final String texto;
  final int meGusta;
  final bool meGustaMio;
  final int comentarios;
  final bool privada;

  /// Lee el esquema `publicacion` de la API. Lanza [FormatException] si falta
  /// un dato obligatorio o trae un filtro desconocido.
  factory Publicacion.deJson(Object? datos) {
    if (datos is! Map<String, dynamic>) {
      throw const FormatException('La publicación no es un objeto');
    }
    final id = datos['id'];
    final imagen = datos['imagenUrl'];
    final filtro = datos['filtro'];
    final creada = datos['creada'];
    if (id is! String ||
        imagen is! String ||
        filtro is! String ||
        creada is! String) {
      throw const FormatException('La publicación está incompleta');
    }
    final conocido = Filtro.desdeCodigo(filtro);
    final fecha = DateTime.tryParse(creada);
    if (conocido == null || fecha == null) {
      throw const FormatException('La publicación trae datos desconocidos');
    }
    int numero(String campo) => datos[campo] is int ? datos[campo] as int : 0;
    final clave = datos['imagenClave'];
    final texto = datos['texto'];
    return Publicacion(
      id: id,
      autor: Autor.deJson(datos['autor']),
      imagen: imagen,
      imagenClave: clave is String ? clave : null,
      filtro: conocido,
      creada: fecha.toLocal(),
      texto: texto is String ? texto : '',
      meGusta: numero('meGusta'),
      meGustaMio: datos['meGustaMio'] == true,
      comentarios: numero('comentarios'),
      privada: datos['privada'] == true,
    );
  }

  Publicacion copyWith({
    String? texto,
    bool? privada,
    int? meGusta,
    bool? meGustaMio,
    int? comentarios,
  }) => Publicacion(
    id: id,
    autor: autor,
    imagen: imagen,
    imagenClave: imagenClave,
    filtro: filtro,
    creada: creada,
    texto: texto ?? this.texto,
    meGusta: meGusta ?? this.meGusta,
    meGustaMio: meGustaMio ?? this.meGustaMio,
    comentarios: comentarios ?? this.comentarios,
    privada: privada ?? this.privada,
  );
}
