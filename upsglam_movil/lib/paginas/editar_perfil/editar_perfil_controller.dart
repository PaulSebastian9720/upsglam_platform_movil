import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/archivo_no_valido.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/perfil.dart';
import 'package:upsglam_movil/repositorios/fotos_repositorio.dart';
import 'package:upsglam_movil/repositorios/perfil_repositorio.dart';

enum ResultadoGuardado {
  guardado,

  /// El servidor no aceptó el nombre; se muestra bajo ese campo.
  nombreRechazado,

  /// El servidor no aceptó la descripción; se muestra bajo ese campo.
  descripcionRechazada,
  sinConexion,
  fallo,
}

enum ResultadoFoto {
  cambiada,

  /// La persona cerró la galería sin elegir.
  cancelada,
  archivoNoValido,
  fotoMuyGrande,
  sinConexion,
  fallo,
}

class EditarPerfilController extends ChangeNotifier {
  EditarPerfilController(this._perfiles, this._fotos) {
    cargar();
  }

  final PerfilRepositorio _perfiles;
  final FotosRepositorio _fotos;

  Perfil? _perfil;
  Perfil? get perfil => _perfil;

  bool _cargando = true;
  bool get cargando => _cargando;

  bool _fallo = false;
  bool get fallo => _fallo;

  bool _guardando = false;
  bool get guardando => _guardando;

  bool _subiendoFoto = false;
  bool get subiendoFoto => _subiendoFoto;

  /// Foto elegida que no se pudo subir por falta de conexión, para reintentar
  /// sin volver a elegirla.
  Foto? _pendiente;

  bool _cerrado = false;

  Future<void> cargar() async {
    _cargando = true;
    _fallo = false;
    notifyListeners();
    try {
      _perfil = await _perfiles.miPerfil();
    } catch (_) {
      _fallo = true;
    }
    _cargando = false;
    _avisar();
  }

  /// Elige una foto de la galería y la sube como avatar. Con [reintentar]
  /// vuelve a subir la que no se pudo enviar, sin pedir otra. Nulo si ya hay
  /// una subida en curso.
  Future<ResultadoFoto?> cambiarFoto({bool reintentar = false}) async {
    if (_subiendoFoto || _guardando) return null;
    _subiendoFoto = true;
    notifyListeners();
    Foto? foto;
    try {
      foto = reintentar ? _pendiente : await _fotos.elegir(paraAvatar: true);
      if (foto == null) return ResultadoFoto.cancelada;
      _pendiente = foto;
      _perfil = await _perfiles.cambiarAvatar(foto);
      await descartarPendiente();
      return ResultadoFoto.cambiada;
    } on ArchivoNoValido {
      return ResultadoFoto.archivoNoValido;
    } on FalloApi catch (e) {
      final resultado = e.sinConexion
          ? ResultadoFoto.sinConexion
          : e.archivoNoValido
          ? ResultadoFoto.archivoNoValido
          : e.fotoMuyGrande
          ? ResultadoFoto.fotoMuyGrande
          : ResultadoFoto.fallo;
      // Solo la falta de conexión se arregla enviando la misma foto.
      if (resultado != ResultadoFoto.sinConexion) await descartarPendiente();
      return resultado;
    } catch (_) {
      await descartarPendiente();
      return ResultadoFoto.fallo;
    } finally {
      _subiendoFoto = false;
      _avisar();
    }
  }

  /// Borra la copia de la foto que quedó sin subir.
  Future<void> descartarPendiente() async {
    final foto = _pendiente;
    _pendiente = null;
    if (foto != null) await _fotos.descartar(foto);
  }

  /// Un segundo toque mientras guarda no hace nada y devuelve nulo.
  Future<ResultadoGuardado?> guardar({
    required String nombre,
    required String descripcion,
  }) async {
    if (_guardando || _subiendoFoto) return null;
    _guardando = true;
    notifyListeners();
    try {
      _perfil = await _perfiles.actualizar(
        nombre: nombre.trim(),
        descripcion: descripcion.trim(),
      );
      return ResultadoGuardado.guardado;
    } on FalloApi catch (e) {
      if (e.sinConexion) return ResultadoGuardado.sinConexion;
      return switch (e.campo) {
        'nombre' => ResultadoGuardado.nombreRechazado,
        'descripcion' => ResultadoGuardado.descripcionRechazada,
        _ => ResultadoGuardado.fallo,
      };
    } catch (_) {
      return ResultadoGuardado.fallo;
    } finally {
      _guardando = false;
      _avisar();
    }
  }

  void _avisar() {
    if (!_cerrado) notifyListeners();
  }

  @override
  void dispose() {
    _cerrado = true;
    // La copia temporal no debe quedar si se sale sin subirla.
    descartarPendiente();
    super.dispose();
  }
}
