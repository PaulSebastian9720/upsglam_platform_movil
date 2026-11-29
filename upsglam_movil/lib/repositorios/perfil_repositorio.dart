import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/perfil.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';
import 'package:upsglam_movil/servicios/sesion/sesion_service.dart';

/// Única fuente de los perfiles. Los errores llegan como `FalloApi`.
///
/// Recuerda en memoria, mientras dura la sesión, el perfil propio: las
/// pantallas lo muestran al instante y lo refrescan con la red. Es una sola
/// entrada, no se escribe en disco y se borra al cerrar la sesión.
class PerfilRepositorio {
  /// [cambiosPublicaciones] y [cambiosSeguimiento] avisan cuando se publica,
  /// edita o elimina una publicación y cuando se sigue o se deja de seguir a
  /// alguien; cada aviso vuelve a pedir el perfil propio en segundo plano,
  /// porque sus contadores pudieron cambiar.
  PerfilRepositorio(
    this._api,
    this._sesion, {
    Listenable? cambiosPublicaciones,
    Listenable? cambiosSeguimiento,
  }) {
    _sesion.cambios.listen((haySesion) {
      if (!haySesion) olvidar();
    });
    cambiosPublicaciones?.addListener(_refrescarEnSegundoPlano);
    cambiosSeguimiento?.addListener(_refrescarEnSegundoPlano);
  }

  final ApiService _api;
  final SesionService _sesion;

  final _guardado = ValueNotifier<Perfil?>(null);

  // Una respuesta solo se guarda si es de la sesión actual y más reciente
  // que la última guardada: así una respuesta tardía no pisa un dato nuevo ni
  // llena el espacio de la cuenta siguiente.
  int _sesionActual = 0;
  int _pedidos = 0;
  int _ultimoGuardado = 0;

  /// Identificador de mi cuenta; vacío si no hay sesión.
  String get miId => _sesion.usuarioId ?? '';

  /// Mi perfil tal como se recordó, o nulo si aún no se pidió en esta
  /// sesión. Avisa cada vez que cambia, por una respuesta del servidor o por
  /// una edición.
  ValueListenable<Perfil?> get perfilGuardado => _guardado;

  /// Borra lo recordado. Se llama al cerrar la sesión.
  void olvidar() {
    _sesionActual++;
    _ultimoGuardado = 0;
    _guardado.value = null;
  }

  /// Pide mi perfil al servidor y lo recuerda. Incluye el correo, que solo
  /// viene en el perfil propio.
  Future<Perfil> miPerfil() => _recordar(() => _api.get('/yo'));

  /// Las publicaciones y los me gusta cuentan solo las públicas, salvo en el
  /// perfil propio.
  Future<Perfil> perfil(String id) async => id == miId
      ? miPerfil()
      : Perfil.deJson(await _api.get('/usuarios/${Uri.encodeComponent(id)}'));

  /// Solo cambian el nombre y la descripción; usuario y correo son fijos.
  Future<Perfil> actualizar({
    required String nombre,
    required String descripcion,
  }) => _recordar(
    () => _api.patch(
      '/yo',
      cuerpo: {'nombre': nombre, 'descripcion': descripcion},
    ),
  );

  /// Sube la foto como avatar (hasta 2 MB) y devuelve el perfil con la nueva
  /// dirección. El avatar anterior lo borra el servidor.
  Future<Perfil> cambiarAvatar(Foto foto) => _recordar(
    () => _api.subir('PUT', '/yo/avatar', campo: 'imagen', archivo: foto.ruta),
  );

  Future<Perfil> _recordar(Future<Object?> Function() pedir) async {
    final sesion = _sesionActual;
    final pedido = ++_pedidos;
    final perfil = Perfil.deJson(await pedir());
    if (sesion == _sesionActual &&
        pedido > _ultimoGuardado &&
        perfil.id == miId) {
      _ultimoGuardado = pedido;
      _guardado.value = perfil;
    }
    return perfil;
  }

  void _refrescarEnSegundoPlano() {
    if (_guardado.value == null) return;
    unawaited(miPerfil().then<void>((_) {}, onError: (Object _) {}));
  }
}
