abstract final class Formatos {
  /// "ahora", "hace 5 min", "hace 3 h", "ayer", "hace 4 días" o la fecha.
  static String hace(DateTime fecha, {DateTime? ahora}) {
    final d = (ahora ?? DateTime.now()).difference(fecha);
    if (d.inMinutes < 1) return 'ahora';
    if (d.inHours < 1) return 'hace ${d.inMinutes} min';
    if (d.inDays < 1) return 'hace ${d.inHours} h';
    if (d.inDays == 1) return 'ayer';
    if (d.inDays < 7) return 'hace ${d.inDays} días';
    return '${fecha.day}/${fecha.month}/${fecha.year}';
  }

  /// Un entero con los miles separados: `1363968` es "1 363 968". Usa el
  /// espacio que no se parte para que la cifra no quede en dos renglones.
  static String entero(int n) {
    final texto = n.abs().toString();
    final grupos = <String>[];
    for (var fin = texto.length; fin > 0; fin -= 3) {
      grupos.insert(0, texto.substring(fin < 3 ? 0 : fin - 3, fin));
    }
    return '${n < 0 ? '-' : ''}${grupos.join('\u00A0')}';
  }

  /// Milisegundos con dos decimales y coma: `12.987` es "12,99".
  static String ms(double valor) {
    final texto = valor.abs().toStringAsFixed(2);
    final partes = texto.split('.');
    final entera = entero(int.parse(partes[0]));
    return '${valor < 0 ? '-' : ''}$entera,${partes[1]}';
  }

  /// Un valor de parámetro: los números llevan coma decimal y al menos un
  /// decimal (`8` es "8,0", `0.25` es "0,25"); el texto va tal cual.
  static String parametro(Object? valor) {
    if (valor is num) {
      final texto = valor == valor.roundToDouble()
          ? valor.toStringAsFixed(1)
          : '$valor';
      return texto.replaceFirst('.', ',');
    }
    return '$valor';
  }
}
