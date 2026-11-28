import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:upsglam_movil/modelos/fallo_sesion.dart';

/// Convierte los errores de Supabase Auth en [FalloSesion] a partir del código
/// del error, nunca de su texto.
abstract final class ErroresAuth {
  static FalloSesion traducir(Object error) {
    if (error is FalloSesion) return error;
    if (error is AuthRetryableFetchException ||
        error is SocketException ||
        error is TimeoutException ||
        error is http.ClientException) {
      return const FalloSesion(TipoFalloSesion.sinConexion);
    }
    if (error is AuthException) {
      return FalloSesion(switch (error.code) {
        'invalid_credentials' => TipoFalloSesion.credencialesIncorrectas,
        'user_already_exists' ||
        'email_exists' => TipoFalloSesion.correoExistente,
        // El disparador del registro falla con un 500 genérico cuando el
        // usuario ya existe o falta un dato.
        'unexpected_failure' when error.statusCode == '500' =>
          TipoFalloSesion.datosRechazados,
        _ => TipoFalloSesion.otro,
      });
    }
    return const FalloSesion(TipoFalloSesion.otro);
  }
}
