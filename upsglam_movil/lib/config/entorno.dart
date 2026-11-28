/// Direcciones y claves públicas del entorno. Se definen al compilar con
/// `--dart-define` y esta es la única clase que las lee.
abstract final class Entorno {
  /// Base de la API del backend, por ejemplo `http://10.0.2.2:8080/api`.
  static const apiUrl = String.fromEnvironment('API_URL');

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// Clave publicable de Supabase. La clave secreta nunca entra en la app.
  static const supabaseClavePublicable = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  /// Nombres de las variables que no se definieron al compilar.
  static List<String> get faltantes => [
    if (apiUrl.isEmpty) 'API_URL',
    if (supabaseUrl.isEmpty) 'SUPABASE_URL',
    if (supabaseClavePublicable.isEmpty) 'SUPABASE_PUBLISHABLE_KEY',
  ];
}
