import 'package:upsglam_movil/modelos/autor.dart';

class Perfil {
  const Perfil({
    required this.id,
    required this.usuario,
    this.nombre = '',
    this.correo,
    this.descripcion = '',
    this.avatar,
    this.publicaciones = 0,
    this.meGusta = 0,
    this.seguidores = 0,
    this.loSigo = false,
  });

  final String id;

  /// Único y no se puede cambiar después de crear la cuenta.
  final String usuario;

  /// Nombre completo; se puede editar.
  final String nombre;

  /// Solo viene en el perfil propio; no se puede editar.
  final String? correo;
  final String descripcion;
  final String? avatar;
  final int publicaciones;
  final int meGusta;
  final int seguidores;
  final bool loSigo;

  /// Lee el esquema `perfil` de la API. El correo solo llega en el propio y
  /// `avatarUrl` es nulo mientras no haya foto. Lanza [FormatException] si
  /// falta un dato obligatorio.
  factory Perfil.deJson(Object? datos) {
    if (datos is! Map<String, dynamic>) {
      throw const FormatException('El perfil no es un objeto');
    }
    final json = datos;
    final id = json['id'];
    final usuario = json['usuario'];
    if (id is! String || usuario is! String) {
      throw const FormatException('El perfil no trae id o usuario');
    }
    int numero(String campo) => json[campo] is int ? json[campo] as int : 0;
    return Perfil(
      id: id,
      usuario: usuario,
      nombre: json['nombre'] as String? ?? '',
      correo: json['correo'] as String?,
      descripcion: json['descripcion'] as String? ?? '',
      avatar: json['avatarUrl'] as String?,
      publicaciones: numero('publicaciones'),
      meGusta: numero('meGusta'),
      seguidores: numero('seguidores'),
      loSigo: json['loSigo'] == true,
    );
  }

  Autor get autor => Autor(id: id, usuario: usuario, avatar: avatar);

  /// El usuario y el correo no se cambian.
  Perfil copyWith({
    String? nombre,
    String? descripcion,
    int? publicaciones,
    int? seguidores,
    bool? loSigo,
  }) => Perfil(
    id: id,
    usuario: usuario,
    nombre: nombre ?? this.nombre,
    correo: correo,
    descripcion: descripcion ?? this.descripcion,
    avatar: avatar,
    publicaciones: publicaciones ?? this.publicaciones,
    meGusta: meGusta,
    seguidores: seguidores ?? this.seguidores,
    loSigo: loSigo ?? this.loSigo,
  );
}
