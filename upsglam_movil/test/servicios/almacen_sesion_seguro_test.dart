import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/servicios/sesion/almacen_sesion_seguro.dart';
import 'package:upsglam_movil/servicios/sesion/almacen_verificador_seguro.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('guarda, lee y borra la sesión en el almacén cifrado', () async {
    const almacen = AlmacenSesionSeguro();
    expect(await almacen.hasAccessToken(), isFalse);
    await almacen.persistSession('{"sesion":1}');
    expect(await almacen.hasAccessToken(), isTrue);
    expect(await almacen.accessToken(), '{"sesion":1}');
    await almacen.removePersistedSession();
    expect(await almacen.accessToken(), isNull);
  });

  test('el verificador PKCE también va al almacén cifrado', () async {
    const almacen = AlmacenVerificadorSeguro();
    await almacen.setItem(key: 'k', value: 'v');
    expect(await almacen.getItem(key: 'k'), 'v');
    await almacen.removeItem(key: 'k');
    expect(await almacen.getItem(key: 'k'), isNull);
  });
}
