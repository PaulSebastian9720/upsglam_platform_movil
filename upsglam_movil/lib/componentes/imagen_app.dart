import 'dart:io';

import 'package:flutter/material.dart';

import 'package:upsglam_movil/tema/app_theme.dart';
import 'package:upsglam_movil/componentes/app_icono.dart';
import 'package:upsglam_movil/componentes/imagen_con_clave.dart';

/// Foto que llena su marco, recortada al centro y sin esquinas redondas.
/// Si la foto no se puede cargar, muestra el icono de alerta y un toque la
/// vuelve a pedir.
class ImagenApp extends StatefulWidget {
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

  @override
  State<ImagenApp> createState() => _ImagenAppState();
}

class _ImagenAppState extends State<ImagenApp> {
  /// Cambia con cada reintento para que la imagen se pida de nuevo.
  int _intento = 0;
  bool _reintentando = false;

  ImageProvider _origen() {
    final ruta = widget.ruta;
    if (widget._archivo) return FileImage(File(ruta));
    if (ruta.startsWith('assets/')) return AssetImage(ruta);
    // Foto guardada en este teléfono, como la original aún sin procesar.
    if (ruta.startsWith('/')) return FileImage(File(ruta));
    final clave = widget.clave;
    if (clave != null) return ImagenConClave(url: ruta, clave: clave);
    return NetworkImage(ruta);
  }

  ImageProvider _proveedor(double lado) => ResizeImage(
    _origen(),
    width: lado.round(),
    height: lado.round(),
    policy: ResizeImagePolicy.fit,
  );

  /// Saca del caché lo que quedó de la carga fallida y la pide otra vez.
  Future<void> _reintentar(ImageProvider proveedor) async {
    if (_reintentando) return;
    _reintentando = true;
    try {
      await proveedor.evict(
        configuration: createLocalImageConfiguration(context),
      );
    } finally {
      _reintentando = false;
    }
    if (mounted) setState(() => _intento++);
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
        final proveedor = _proveedor(lado);
        return ColoredBox(
          color: campo,
          child: Image(
            key: ValueKey(_intento),
            image: proveedor,
            width: marco.maxWidth,
            height: marco.maxHeight,
            fit: BoxFit.cover,
            semanticLabel: widget.descripcion,
            errorBuilder: (_, _, _) => Semantics(
              button: true,
              label: 'Reintentar cargar la foto: ${widget.descripcion}',
              excludeSemantics: true,
              onTap: () => _reintentar(proveedor),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _reintentar(proveedor),
                child: const Center(
                  child: AppIcono(Iconos.alerta, tamano: AppMedida.iconoAlerta),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
