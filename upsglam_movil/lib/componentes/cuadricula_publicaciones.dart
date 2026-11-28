import 'package:flutter/material.dart';

import 'package:upsglam_movil/componentes/imagen_app.dart';
import 'package:upsglam_movil/componentes/lista_paginada.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';
import 'package:upsglam_movil/tema/app_theme.dart';

/// Cuadrícula de 3 columnas, paginada por cursor, para un
/// `CustomScrollView`: perfil, perfil de otra persona y mis publicaciones.
/// Las páginas se piden con [cargarPagina] a medida que se llega al final.
class CuadriculaPublicaciones extends StatelessWidget {
  const CuadriculaPublicaciones({
    super.key,
    required this.cargarPagina,
    required this.vacia,
    required this.fallo,
    this.control,
    this.alPulsar,
    this.encima,
    this.visible,
  });

  /// Pide la página que sigue a un cursor; el cursor es nulo en la primera.
  final Future<Pagina<Publicacion>> Function(String? cursor) cargarPagina;

  /// Se muestra si la primera página no trae publicaciones.
  final WidgetBuilder vacia;

  /// Se muestra si falla la primera página; recibe cómo reintentar.
  final Widget Function(BuildContext context, VoidCallback reintentar) fallo;

  /// Permite volver a pedir la cuadrícula desde la primera página.
  final ControlListaPaginada? control;

  final ValueChanged<Publicacion>? alPulsar;

  /// Lo que se dibuja sobre cada foto, como la marca de privada.
  final Widget Function(Publicacion)? encima;

  /// La publicación con los cambios que la pantalla hizo después de pedirla,
  /// por ejemplo su privacidad. Sin ella se muestra tal como llegó.
  final Publicacion Function(Publicacion)? visible;

  static const _celdas = 3;

  static const _cuadricula = SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: _celdas,
    mainAxisSpacing: AppMedida.separacionCelda,
    crossAxisSpacing: AppMedida.separacionCelda,
    mainAxisExtent: AppMedida.celdaAlto,
  );

  @override
  Widget build(BuildContext context) => ListaPaginada<Publicacion>(
    enSliver: true,
    cuadricula: _cuadricula,
    control: control,
    cargarPagina: cargarPagina,
    id: (p) => p.id,
    cargando: (_) => const _CeldasCargando(),
    vacia: vacia,
    fallo: fallo,
    construir: (context, original) {
      final publicacion = visible?.call(original) ?? original;
      return Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            onTap: alPulsar == null ? null : () => alPulsar!(publicacion),
            child: ImagenApp.recurso(
              publicacion.imagen,
              clave: publicacion.imagenClave,
              descripcion: publicacion.texto.isEmpty
                  ? 'Foto con ${publicacion.filtro.nombre}'
                  : publicacion.texto,
            ),
          ),
          if (encima != null) encima!(publicacion),
        ],
      );
    },
  );
}

/// Celdas grises con la forma de la cuadrícula mientras llega la primera
/// página. Son filas fijas y no una cuadrícula, porque el aviso de la primera
/// página se mide al construirse.
class _CeldasCargando extends StatelessWidget {
  const _CeldasCargando();

  static const _filas = 3;

  @override
  Widget build(BuildContext context) {
    final campo = Theme.of(context).colorScheme.surfaceContainerHighest;
    Widget fila() => SizedBox(
      height: AppMedida.celdaAlto,
      child: Row(
        spacing: AppMedida.separacionCelda,
        children: [
          for (var i = 0; i < CuadriculaPublicaciones._celdas; i++)
            Expanded(child: ColoredBox(color: campo)),
        ],
      ),
    );
    return Column(
      spacing: AppMedida.separacionCelda,
      children: [for (var i = 0; i < _filas; i++) fila()],
    );
  }
}
