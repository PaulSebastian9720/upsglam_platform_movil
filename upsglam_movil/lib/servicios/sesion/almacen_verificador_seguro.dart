import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Guarda en el almacén cifrado el verificador que Supabase genera al iniciar
/// un flujo PKCE, para que ningún dato de la sesión pase por Shared
/// Preferences.
class AlmacenVerificadorSeguro extends GotrueAsyncStorage {
  const AlmacenVerificadorSeguro([
    this._almacen = const FlutterSecureStorage(),
  ]);

  final FlutterSecureStorage _almacen;

  @override
  Future<String?> getItem({required String key}) => _almacen.read(key: key);

  @override
  Future<void> setItem({required String key, required String value}) =>
      _almacen.write(key: key, value: value);

  @override
  Future<void> removeItem({required String key}) => _almacen.delete(key: key);
}
