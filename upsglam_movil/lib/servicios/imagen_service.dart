import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter_image_compress/flutter_image_compress.dart';

/// Convierte [ruta] en un WEBP en [destino], con el lado mayor de [lado] px
/// como máximo y la [calidad] dada. Devuelve la ruta, o nulo si falla.
typedef Convertidor =
    Future<String?> Function(
      String ruta,
      String destino, {
      required int lado,
      required int calidad,
    });

/// Deja la foto lista para enviar: WEBP, calidad 85 y lado mayor de
/// [ladoMaximo] px como máximo, sin agrandar las pequeñas. El avatar se reduce
/// más para entrar en el límite del backend.
class ImagenService {
  ImagenService({Convertidor? convertir}) : _convertir = convertir ?? _plugin;

  static const ladoMaximo = 2560;
  static const calidad = 85;

  /// Lado mayor del avatar. Se muestra a 132 px como máximo.
  static const ladoAvatar = 1024;

  /// El backend rechaza un avatar de más de 2 MB; se deja margen.
  static const bytesMaximosAvatar = 1900000;

  /// Del más fiel al más pequeño: se usa el primero que cabe en el límite.
  static const _intentosAvatar = [
    (lado: ladoAvatar, calidad: calidad),
    (lado: ladoAvatar, calidad: 60),
    (lado: 512, calidad: 60),
  ];

  final Convertidor _convertir;

  /// Ruta del WEBP nuevo junto a la original, o nulo si no se pudo convertir.
  Future<String?> optimizar(String ruta) => _convertir(
    ruta,
    _destino(ruta, 'lista'),
    lado: ladoMaximo,
    calidad: calidad,
  );

  /// Como [optimizar], pero con el tamaño del avatar: reduce hasta que el
  /// archivo pese menos que [bytesMaximosAvatar].
  Future<String?> optimizarAvatar(String ruta) async {
    String? salida;
    for (final intento in _intentosAvatar) {
      if (salida != null) await _borrar(salida);
      salida = await _convertir(
        ruta,
        _destino(ruta, 'avatar'),
        lado: intento.lado,
        calidad: intento.calidad,
      );
      if (salida == null) return null;
      if (await File(salida).length() <= bytesMaximosAvatar) return salida;
    }
    return salida;
  }

  String _destino(String ruta, String sufijo) =>
      '${ruta.replaceFirst(RegExp(r'\.[^./]*$'), '')}_$sufijo.webp';

  Future<void> _borrar(String ruta) async {
    try {
      await File(ruta).delete();
    } on FileSystemException {
      // Ya no estaba.
    }
  }

  static Future<String?> _plugin(
    String ruta,
    String destino, {
    required int lado,
    required int calidad,
  }) async {
    // La biblioteca reduce hasta que un lado llegue al mínimo pedido. Pidiendo
    // el lado corto final en los dos ejes, el resultado no depende de si la
    // foto viene girada.
    final corto = await _ladoCortoFinal(ruta, lado);
    final hecho = await FlutterImageCompress.compressAndGetFile(
      ruta,
      destino,
      minWidth: corto,
      minHeight: corto,
      quality: calidad,
      format: CompressFormat.webp,
    );
    return hecho?.path;
  }

  static Future<int> _ladoCortoFinal(String ruta, int lado) async {
    try {
      final datos = await ui.ImmutableBuffer.fromFilePath(ruta);
      final foto = await ui.ImageDescriptor.encoded(datos);
      final (corto, largo) = (
        min(foto.width, foto.height),
        max(foto.width, foto.height),
      );
      foto.dispose();
      datos.dispose();
      if (largo <= lado) return corto;
      return (corto * lado / largo).round();
    } on Exception {
      // Formato que Flutter no lee (HEIC en algunos Android): se asume 3:4.
      return lado * 3 ~/ 4;
    }
  }
}
