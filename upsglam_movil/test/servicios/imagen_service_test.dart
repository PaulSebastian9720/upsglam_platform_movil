import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/servicios/imagen_service.dart';

void main() {
  late Directory carpeta;
  late List<({int lado, int calidad})> intentos;

  setUp(() {
    carpeta = Directory.systemTemp.createTempSync('imagen_prueba');
    intentos = [];
  });
  tearDown(() => carpeta.deleteSync(recursive: true));

  /// Cada intento escribe un archivo del peso que toque, de la lista dada.
  ImagenService servicio(List<int?> pesos) => ImagenService(
    convertir: (ruta, destino, {required lado, required calidad}) async {
      final peso = pesos[intentos.length];
      intentos.add((lado: lado, calidad: calidad));
      if (peso == null) return null;
      File(destino).writeAsBytesSync(List.filled(peso, 1));
      return destino;
    },
  );

  String foto() => '${carpeta.path}/foto.jpg';

  test('la foto normal usa el lado y la calidad de siempre', () async {
    final ruta = await servicio([5000000]).optimizar(foto());
    expect(ruta, '${carpeta.path}/foto_lista.webp');
    expect(intentos, [(lado: 2560, calidad: 85)]);
  });

  test('el avatar usa 1024 px y calidad 85 si ya cabe', () async {
    final ruta = await servicio([800000]).optimizarAvatar(foto());
    expect(ruta, '${carpeta.path}/foto_avatar.webp');
    expect(intentos, [(lado: 1024, calidad: 85)]);
    expect(File(ruta!).lengthSync(), lessThan(2 * 1024 * 1024));
  });

  test('si no cabe, baja la calidad y luego el tamaño', () async {
    final ruta = await servicio([
      3000000,
      2500000,
      900000,
    ]).optimizarAvatar(foto());
    expect(intentos, [
      (lado: 1024, calidad: 85),
      (lado: 1024, calidad: 60),
      (lado: 512, calidad: 60),
    ]);
    expect(File(ruta!).lengthSync(), 900000);
    expect(
      carpeta.listSync(),
      hasLength(1),
    ); // los intentos grandes se borraron
  });

  test('si no se puede convertir, devuelve nulo', () async {
    expect(await servicio([null]).optimizarAvatar(foto()), isNull);
    expect(intentos, hasLength(1));
  });
}
