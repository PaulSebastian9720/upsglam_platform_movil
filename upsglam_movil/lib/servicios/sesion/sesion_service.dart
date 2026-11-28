import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:upsglam_movil/config/entorno.dart';
import 'package:upsglam_movil/modelos/fallo_sesion.dart';
import 'package:upsglam_movil/servicios/sesion/almacen_sesion_seguro.dart';
import 'package:upsglam_movil/servicios/sesion/almacen_verificador_seguro.dart';
import 'package:upsglam_movil/servicios/sesion/errores_auth.dart';

/// Envuelve Supabase Auth. Es el único que conoce la sesión y lee el token;
/// solo `ApiService` lo envía al backend.
class SesionService {
  SesionService(this._auth);

  final GoTrueClient _auth;

  Future<void>? _renovando;
  bool _renovada = false;

  /// Inicializa Supabase con la sesión guardada y espera a que se renueve si
  /// ya había caducado, para decidir la primera pantalla con la sesión real.
  static Future<SesionService> iniciar() async {
    await Supabase.initialize(
      url: Entorno.supabaseUrl,
      publishableKey: Entorno.supabaseClavePublicable,
      authOptions: const FlutterAuthClientOptions(
        localStorage: AlmacenSesionSeguro(),
        pkceAsyncStorage: AlmacenVerificadorSeguro(),
        detectSessionInUri: false,
      ),
    );
    final servicio = SesionService(Supabase.instance.client.auth);
    if (servicio._auth.currentSession?.isExpired ?? false) {
      await servicio.renovar();
    }
    return servicio;
  }

  bool get haySesion => _auth.currentSession != null;

  /// Identificador de la persona con sesión, el mismo que usa el backend;
  /// nulo sin sesión.
  String? get usuarioId => _auth.currentUser?.id;

  /// Verdadero con sesión y falso sin ella, cada vez que cambia.
  Stream<bool> get cambios =>
      _auth.onAuthStateChange.map((e) => e.session != null).distinct();

  /// Token de acceso vigente, renovado si hacía falta; nulo sin sesión.
  Future<String?> token() async {
    final sesion = _auth.currentSession;
    if (sesion == null) return null;
    if (sesion.isExpired && !await renovar()) return null;
    return _auth.currentSession?.accessToken;
  }

  /// Renueva el token con el de refresco. Varias llamadas simultáneas
  /// comparten una sola renovación, porque el de refresco solo sirve una vez.
  Future<bool> renovar() async {
    final en = _renovando ??= _renovar().whenComplete(() => _renovando = null);
    await en;
    return _renovada;
  }

  Future<void> _renovar() async {
    try {
      _renovada = (await _auth.refreshSession()).session != null;
    } catch (_) {
      _renovada = false;
    }
  }

  Future<void> iniciarSesion({
    required String correo,
    required String clave,
  }) async {
    try {
      await _auth.signInWithPassword(
        email: correo.trim().toLowerCase(),
        password: clave,
      );
    } catch (e) {
      throw ErroresAuth.traducir(e);
    }
  }

  /// Crea la cuenta con `nombre` y `usuario` en los metadatos; el servidor
  /// crea el perfil con ellos.
  Future<void> crearCuenta({
    required String nombre,
    required String usuario,
    required String correo,
    required String clave,
  }) async {
    final AuthResponse respuesta;
    try {
      respuesta = await _auth.signUp(
        email: correo.trim().toLowerCase(),
        password: clave,
        data: {'nombre': nombre.trim(), 'usuario': usuario.trim()},
      );
    } catch (e) {
      throw ErroresAuth.traducir(e);
    }
    // Si Supabase pide confirmar el correo, un correo ya registrado responde
    // sin error y con una cuenta sin identidades.
    if (respuesta.user?.identities?.isEmpty ?? false) {
      throw const FalloSesion(TipoFalloSesion.correoExistente);
    }
    if (respuesta.session == null) {
      throw const FalloSesion(TipoFalloSesion.otro);
    }
  }

  /// Borra la sesión del teléfono; si el servidor no responde, la sesión local
  /// ya está cerrada.
  Future<void> cerrarSesion() async {
    try {
      await _auth.signOut();
    } catch (_) {
      // El token local ya se eliminó antes de avisar al servidor.
    }
  }
}
