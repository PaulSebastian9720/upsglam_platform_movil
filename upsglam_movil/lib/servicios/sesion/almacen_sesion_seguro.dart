import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Guarda la sesión de Supabase en el almacén cifrado del teléfono (Keystore
/// en Android, Keychain en iOS) en vez de Shared Preferences.
class AlmacenSesionSeguro extends LocalStorage {
  const AlmacenSesionSeguro([this._almacen = const FlutterSecureStorage()]);

  static const _clave = 'upsglam.sesion';

  final FlutterSecureStorage _almacen;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async => await accessToken() != null;

  @override
  Future<String?> accessToken() async {
    try {
      return await _almacen.read(key: _clave);
    } catch (_) {
      return null; // un almacén ilegible equivale a no tener sesión
    }
  }

  @override
  Future<void> persistSession(String persistSessionString) =>
      _almacen.write(key: _clave, value: persistSessionString);

  @override
  Future<void> removePersistedSession() => _almacen.delete(key: _clave);
}
