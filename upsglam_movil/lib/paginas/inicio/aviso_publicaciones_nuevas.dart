import 'package:flutter/material.dart';

import 'package:upsglam_movil/tema/app_theme.dart';

/// Pastilla flotante de Inicio que avisa de publicaciones nuevas de otras
/// personas. Solo lleva texto; al tocarla, Inicio sube al tope y se recarga.
///
/// Los colores salen del tema: fondo y borde de los campos, el texto normal y
/// un anillo del color del fondo de la pantalla que la separa de las
/// fotos.
class AvisoPublicacionesNuevas extends StatelessWidget {
  const AvisoPublicacionesNuevas({
    super.key,
    required this.cantidad,
    required this.alPulsar,
  }) : assert(cantidad > 0, 'Sin publicaciones nuevas no hay aviso');

  final int cantidad;
  final VoidCallback alPulsar;

  /// «1 publicación nueva» o «N publicaciones nuevas».
  static String texto(int cantidad) =>
      cantidad == 1 ? '1 publicación nueva' : '$cantidad publicaciones nuevas';

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final forma = StadiumBorder(
      side: BorderSide(color: esquema.outline, width: AppMedida.avisoBorde),
    );
    return Semantics(
      button: true,
      label: 'Ver ${texto(cantidad)}',
      excludeSemantics: true,
      onTap: alPulsar,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          shadows: [
            BoxShadow(
              color: tema.scaffoldBackgroundColor,
              spreadRadius: AppMedida.avisoAnillo,
            ),
          ],
        ),
        child: Material(
          color: esquema.surfaceContainerHighest,
          shape: forma,
          child: InkWell(
            customBorder: forma,
            onTap: alPulsar,
            child: SizedBox(
              height: AppMedida.avisoAlto,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppMedida.avisoRelleno,
                ),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    texto(cantidad),
                    maxLines: 1,
                    softWrap: false,
                    style: tema.textTheme.titleMedium,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
