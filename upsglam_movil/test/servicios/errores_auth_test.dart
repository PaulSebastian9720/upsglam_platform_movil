import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:upsglam_movil/modelos/fallo_sesion.dart';
import 'package:upsglam_movil/servicios/sesion/errores_auth.dart';

void main() {
  TipoFalloSesion tipo(Object error) => ErroresAuth.traducir(error).tipo;

  test('credenciales incorrectas por código', () {
    expect(
      tipo(
        const AuthApiException(
          'cualquier texto',
          statusCode: '400',
          code: 'invalid_credentials',
        ),
      ),
      TipoFalloSesion.credencialesIncorrectas,
    );
  });

  test('correo ya registrado por código', () {
    for (final codigo in ['user_already_exists', 'email_exists']) {
      expect(
        tipo(AuthApiException('x', statusCode: '422', code: codigo)),
        TipoFalloSesion.correoExistente,
      );
    }
  });

  test('el 500 del disparador del registro son datos rechazados', () {
    expect(
      tipo(
        const AuthApiException(
          'Database error saving new user',
          statusCode: '500',
          code: 'unexpected_failure',
        ),
      ),
      TipoFalloSesion.datosRechazados,
    );
  });

  test('sin red es sinConexion', () {
    for (final error in [
      AuthRetryableFetchException(),
      const SocketException('x'),
      TimeoutException('x'),
    ]) {
      expect(tipo(error), TipoFalloSesion.sinConexion);
    }
  });

  test('el resto es otro', () {
    expect(
      tipo(
        const AuthApiException(
          'x',
          statusCode: '429',
          code: 'over_request_rate_limit',
        ),
      ),
      TipoFalloSesion.otro,
    );
    expect(tipo(StateError('x')), TipoFalloSesion.otro);
  });
}
