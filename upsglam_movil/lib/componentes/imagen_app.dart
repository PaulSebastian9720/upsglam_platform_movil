import 'dart:io';

import 'package:flutter/material.dart';

import 'package:upsglam_movil/tema/app_theme.dart';
import 'package:upsglam_movil/componentes/app_icono.dart';
import 'package:upsglam_movil/componentes/imagen_con_clave.dart';

/// Foto dentro de un marco fijo y sin esquinas redondas. Por omisión se ve
/// completa, sin deformarla ni recortarla: si su proporción no coincide con la
/// del marco, quedan bandas del color de superficie del tema, distinto del fondo de la página, de modo
/// que el marco se lee como un cuadro fijo. Con [recortar] llena
/// el marco y se recorta al centro, como en un avatar circular.
/// Si la foto no se puede cargar, muestra el icono de alerta y un toque la
/// vuelve a pedir.
class ImagenApp extends StatefulWidget {
  /// Foto guardada en el teléfono, como la recién tomada.
  const ImagenApp.archivo(
    this.ruta, {
    super.key,
    required this.descripcion,
    this.recortar = false,
  }) : _archivo = true,
       clave = null;

  /// Foto de una publicación o de un perfil: un asset de prueba o una URL del
  /// servidor. Con [clave], la ruta estable del archivo en el servidor, la
  /// imagen se guarda en el caché con esa clave y no con la URL.
  const ImagenApp.recurso(
    this.ruta, {
    super.key,
    required this.descripcion,
    this.clave,
    this.recortar = false,
  }) : _archivo = false;

  final String ruta;
  final bool _archivo;
  final String descripcion;
  final String? clave;

  /// Llena el marco y recorta al centro en vez de mostrar la foto completa.
  final bool recortar;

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
    final tema = Theme.of(context);
    final campo = tema.colorScheme.surfaceContainerHighest;
    final recortar = widget.recortar;
    return LayoutBuilder(
      builder: (context, marco) {
        // Se decodifica al tamaño del marco, con margen.
        final lado =
            (marco.maxWidth + marco.maxHeight) *
            MediaQuery.devicePixelRatioOf(context);
        final proveedor = _proveedor(lado);
        // Las bandas de una foto completa son del color de superficie del tema;
        // mientras carga, y si falla, el marco es un bloque de color campo.
        return ColoredBox(
          color: recortar ? campo : tema.colorScheme.surface,
          child: Image(
            key: ValueKey(_intento),
            image: proveedor,
            width: marco.maxWidth,
            height: marco.maxHeight,
            fit: recortar ? BoxFit.cover : BoxFit.contain,
            semanticLabel: widget.descripcion,
            frameBuilder: recortar
                ? null
                : (_, foto, fotograma, sincrona) =>
                      sincrona || fotograma != null
                      ? foto
                      : SizedBox(
                          width: marco.maxWidth,
                          height: marco.maxHeight,
                          child: ColoredBox(color: campo),
                        ),
            errorBuilder: (_, _, _) => Semantics(
              button: true,
              label: 'Reintentar cargar la foto: ${widget.descripcion}',
              excludeSemantics: true,
              onTap: () => _reintentar(proveedor),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _reintentar(proveedor),
                child: ColoredBox(
                  color: campo,
                  child: const Center(
                    child: AppIcono(
                      Iconos.alerta,
                      tamano: AppMedida.iconoAlerta,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
