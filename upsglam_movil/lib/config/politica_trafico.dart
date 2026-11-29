/// Decide qué direcciones puede usar la aplicación de publicación.
///
/// El tráfico cifrado (`https`) siempre se permite. El tráfico sin cifrar
/// (`http`) solo se permite hacia el host de la dirección de la API con que se
/// construyó la aplicación, y únicamente si esa dirección usa `http`: sin
/// subdominios y sin distinguir puertos. Es una regla pura, sin red.
class PoliticaTrafico {
  /// [apiUrl] es el valor de `API_URL`. Si está vacía, no es una dirección
  /// válida o usa `https`, ningún destino `http` queda permitido.
  PoliticaTrafico(String apiUrl) : _hostHttp = _hostSinCifrar(apiUrl);

  final String? _hostHttp;

  /// Host al que se permite `http`, o `null` si no se permite ninguno.
  String? get hostHttpPermitido => _hostHttp;

  /// Indica si la aplicación puede abrir una conexión hacia [destino].
  bool permite(Uri destino) {
    if (destino.isScheme('https')) return true;
    if (!destino.isScheme('http')) return false;
    final permitido = _hostHttp;
    return permitido != null && destino.host.toLowerCase() == permitido;
  }

  static String? _hostSinCifrar(String apiUrl) {
    final uri = Uri.tryParse(apiUrl.trim());
    if (uri == null || !uri.isScheme('http') || uri.host.isEmpty) return null;
    return uri.host.toLowerCase();
  }
}
