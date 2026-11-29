import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:upsglam_movil/componentes/zoom_en_sitio.dart';
import 'package:upsglam_movil/componentes/aviso_filtro.dart';
import 'package:upsglam_movil/componentes/app_icono.dart';
import 'package:upsglam_movil/componentes/boton_principal.dart';
import 'package:upsglam_movil/componentes/boton_redondo.dart';
import 'package:upsglam_movil/componentes/imagen_app.dart';
import 'package:upsglam_movil/componentes/selector_filtro.dart';
import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/nivel_filtro.dart';
import 'package:upsglam_movil/modelos/resultado_filtro.dart';
import 'package:upsglam_movil/rutas/rutas.dart';
import 'package:upsglam_movil/tema/app_theme.dart';
import 'package:upsglam_movil/paginas/editar/componentes/fila_niveles.dart';
import 'package:upsglam_movil/paginas/editar/editar_controller.dart';

class EditarPage extends StatelessWidget {
  const EditarPage({super.key, required this.foto});

  final Foto foto;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => EditarController(context.read(), foto),
    child: const _EditarVista(),
  );
}

class _EditarVista extends StatefulWidget {
  const _EditarVista();

  @override
  State<_EditarVista> createState() => _EditarVistaState();
}

class _EditarVistaState extends State<_EditarVista> {
  /// Toca una rueda o una miniatura de nivel. Un filtro con niveles solo abre
  /// su fila; los demás se piden al servidor, y se avisa si no se pudo.
  /// Reintentar repite la solicitud con la misma foto, el mismo filtro y el
  /// mismo nivel; si la foto no sirve, se vuelve a la cámara para elegir otra.
  Future<void> _elegir(Filtro filtro, [NivelFiltro? nivel]) async {
    final resultado = await context.read<EditarController>().elegirFiltro(
      filtro,
      nivel: nivel,
    );
    if (!mounted ||
        resultado == null ||
        resultado == ResultadoFiltro.aplicado) {
      return;
    }
    final accion = await avisarFiltroFallido(context, resultado);
    if (!accion || !mounted) return;
    if (resultado == ResultadoFiltro.archivoNoValido ||
        resultado == ResultadoFiltro.fotoMuyGrande) {
      context.pop();
    } else {
      await _elegir(filtro, nivel);
    }
  }

  void _publicar(EditarController editar) =>
      context.push(Rutas.publicar, extra: editar.foto);

  @override
  Widget build(BuildContext context) {
    final editar = context.watch<EditarController>();
    final resultado = editar.resultado;
    final tema = Theme.of(context);
    final fondo = tema.scaffoldBackgroundColor;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Detrás de la barra del teléfono siempre está el fondo del tema, no la
      // foto: los iconos son claros en el tema oscuro y oscuros en el claro.
      value: tema.brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: Column(
          children: [
            Expanded(
              // La foto empieza bajo la barra del teléfono, para que sus
              // iconos se lean siempre sobre el fondo del tema.
              child: SafeArea(
                bottom: false,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ZoomEnSitio(
                      child: resultado?.resultado == null
                          ? ImagenApp.archivo(
                              editar.rutaOriginal,
                              descripcion: 'Tu foto',
                            )
                          : ImagenApp.recurso(
                              resultado!.resultado!,
                              clave: resultado.resultadoClave,
                              descripcion:
                                  'Tu foto con ${resultado.filtro.nombre}',
                            ),
                    ),
                    SafeArea(
                      minimum: const EdgeInsets.all(AppEspacio.base),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: BotonRedondo(
                          icono: Iconos.atras,
                          descripcion: 'Volver a la cámara',
                          alPulsar: () => context.pop(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ColoredBox(
              color: fondo,
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.only(bottom: AppEspacio.base),
                child: Column(
                  children: [
                    const SizedBox(height: AppEspacio.base),
                    SelectorFiltro(
                      elegido: editar.elegido,
                      cargando: editar.aplicando,
                      alElegir: _elegir,
                    ),
                    // La fila de niveles del filtro tocado: sus miniaturas de
                    // ejemplo, sin ningún nivel marcado hasta tocar una.
                    if (editar.abierto case final abierto?)
                      Padding(
                        padding: const EdgeInsets.only(top: AppEspacio.m),
                        child: FilaNiveles(
                          // Cada filtro tiene su propia fila, que vuelve al
                          // principio al cambiar de filtro.
                          key: ValueKey(abierto),
                          niveles: abierto.niveles,
                          marcado: editar.marcado,
                          aplicando: editar.aplicandoNivel,
                          alElegir: (nivel) => _elegir(nivel.filtro, nivel),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppEspacio.base,
                        AppEspacio.l,
                        AppEspacio.base,
                        0,
                      ),
                      child: BotonPrincipal(
                        texto: 'Publicar',
                        // Solo se publica una foto con un filtro aplicado (la
                        // original no tiene procesamiento en el servidor) y,
                        // con uno en camino, la foto aún no es la final.
                        alPulsar:
                            editar.aplicando != null || !editar.sePuedePublicar
                            ? null
                            : () => _publicar(editar),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
