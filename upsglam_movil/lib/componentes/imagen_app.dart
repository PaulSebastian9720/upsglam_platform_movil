import 'dart:io';

import 'package:flutter/material.dart';

import 'package:upsglam_movil/tema/app_theme.dart';
import 'package:upsglam_movil/componentes/app_icono.dart';
import 'package:upsglam_movil/componentes/imagen_con_clave.dart';

/// Foto que llena su marco, recortada al centro y sin esquinas redondas.
class ImagenApp extends StatelessWidget {
  /// Foto guardada en el teléfono, como la recién tomada.
  const ImagenApp.archivo(this.ruta, {super.key, required this.descripcion})
    : _archivo = true,
      clave = null;

  /// Foto de una publicación o de un perfil: un asset de prueba o una URL del
  /// servidor. Con [clave], la ruta estable del archivo en el servidor, la
  /// imagen se guarda en el caché con esa clave y no con la URL.
  const ImagenApp.recurso(
    this.ruta, {
    super.key,
    required this.descripcion,
    this.clave,
  }) : _archivo = false;

  final String ruta;
  final bool _archivo;
  final String descripcion;
  final String? clave;

  ImageProvider _origen() {
    if (_archivo) return FileImage(File(ruta));
    if (ruta.startsWith('assets/')) return AssetImage(ruta);
    // Publicación hecha en este teléfono, mientras no hay servidor.
    if (ruta.startsWith('/')) return FileImage(File(ruta));
    if (clave != null) return ImagenConClave(url: ruta, clave: clave!);
    return NetworkImage(ruta);
  }

  @override
  Widget build(BuildContext context) {
    final campo = Theme.of(context).colorScheme.surfaceContainerHighest;
    return LayoutBuilder(
      builder: (context, marco) {
        // Se decodifica al tamaño del marco, con margen para el recorte.
        final lado =
            (marco.maxWidth + marco.maxHeight) *
            MediaQuery.devicePixelRatioOf(context);
        return ColoredBox(
          color: campo,
          child: Image(
            image: ResizeImage(
              _origen(),
              width: lado.round(),
              height: lado.round(),
              policy: ResizeImagePolicy.fit,
            ),
            width: marco.maxWidth,
            height: marco.maxHeight,
            fit: BoxFit.cover,
            semanticLabel: descripcion,
            errorBuilder: (_, _, _) => const Center(
              child: AppIcono(Iconos.alerta, tamano: AppMedida.iconoAlerta),
            ),
          ),
        );
      },
    );
  }
}
