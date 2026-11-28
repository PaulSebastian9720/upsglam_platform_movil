import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/perfil.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';
import 'package:upsglam_movil/servicios/sesion/sesion_service.dart';

/// Única fuente de los perfiles. Los errores llegan como `FalloApi`.
class PerfilRepositorio {
  PerfilRepositorio(this._api, this._sesion);

  final ApiService _api;
  final SesionService _sesion;

  /// Identificador de mi cuenta; vacío si no hay sesión.
  String get miId => _sesion.usuarioId ?? '';

  /// Incluye el correo, que solo viene en el perfil propio.
  Future<Perfil> miPerfil() async => Perfil.deJson(await _api.get('/yo'));

  /// Las publicaciones y los me gusta cuentan solo las públicas, salvo en el
  /// perfil propio.
  Future<Perfil> perfil(String id) async => id == miId
      ? miPerfil()
      : Perfil.deJson(await _api.get('/usuarios/${Uri.encodeComponent(id)}'));

  /// Solo cambian el nombre y la descripción; usuario y correo son fijos.
  Future<Perfil> actualizar({
    required String nombre,
    required String descripcion,
  }) async => Perfil.deJson(
    await _api.patch(
      '/yo',
      cuerpo: {'nombre': nombre, 'descripcion': descripcion},
    ),
  );

  /// Sube la foto como avatar (hasta 2 MB) y devuelve el perfil con la nueva
  /// dirección. El avatar anterior lo borra el servidor.
  Future<Perfil> cambiarAvatar(Foto foto) async => Perfil.deJson(
    await _api.subir('PUT', '/yo/avatar', campo: 'imagen', archivo: foto.ruta),
  );
}
