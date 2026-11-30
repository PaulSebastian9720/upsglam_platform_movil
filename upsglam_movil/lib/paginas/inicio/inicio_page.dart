import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoSliverRefreshControl;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:upsglam_movil/componentes/estado_vacio.dart';
import 'package:upsglam_movil/componentes/lista_paginada.dart';
import 'package:upsglam_movil/componentes/tarjeta_publicacion.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';
import 'package:upsglam_movil/paginas/inicio/aviso_publicaciones_nuevas.dart';
import 'package:upsglam_movil/paginas/inicio/indicador_recarga.dart';
import 'package:upsglam_movil/paginas/inicio/inicio_controller.dart';
import 'package:upsglam_movil/rutas/rutas.dart';
import 'package:upsglam_movil/tema/app_theme.dart';

class InicioPage extends StatelessWidget {
  const InicioPage({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) =>
        InicioController(context.read(), context.read(), context.read()),
    child: const _InicioVista(),
  );
}

class _InicioVista extends StatefulWidget {
  const _InicioVista();

  @override
  State<_InicioVista> createState() => _InicioVistaState();
}

class _InicioVistaState extends State<_InicioVista> {
  final _desplazamiento = ScrollController();

  @override
  void dispose() {
    _desplazamiento.dispose();
    super.dispose();
  }

  /// Tocar el aviso: sube al tope y vuelve a pedir la lista desde el
  /// principio, que ya trae las publicaciones nuevas.
  void _verNuevas(InicioController inicio) {
    unawaited(inicio.recargar());
    if (!_desplazamiento.hasClients) return;
    unawaited(
      _desplazamiento.animateTo(
        0,
        duration: AppDuracion.subirAlTope,
        curve: Curves.easeOut,
      ),
    );
  }

  Future<void> _comentarios(BuildContext context, Publicacion p) async {
    final inicio = context.read<InicioController>();
    await context.push(Rutas.comentarios(p.id));
    await inicio.actualizar(p.id); // el número de comentarios cambió
  }

  /// En el perfil de otra persona puede cambiar a quién sigo; la lista no se
  /// vuelve a pedir, porque editar o eliminar ya avisa el repositorio.
  Future<void> _abrir(BuildContext context, String ruta) async {
    final inicio = context.read<InicioController>();
    await context.push(ruta);
    await inicio.cargarSeguidos();
  }

  @override
  Widget build(BuildContext context) {
    final inicio = context.watch<InicioController>();
    final tema = Theme.of(context);
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: SafeArea(
              bottom: false,
              child: _lista(context, inicio, tema),
            ),
          ),
          // El aviso solo existe en Inicio: en otra pestaña, la pantalla no
          // está a la vista y los avisos esperan en el controlador.
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppMedida.avisoAbajo),
              child: AnimatedSwitcher(
                duration: AppDuracion.aviso,
                child: inicio.nuevas == 0
                    ? const SizedBox.shrink()
                    : AvisoPublicacionesNuevas(
                        cantidad: inicio.nuevas,
                        alPulsar: () => _verNuevas(inicio),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _lista(BuildContext context, InicioController inicio, ThemeData tema) {
    return CustomScrollView(
      controller: _desplazamiento,
      // Rebota también en Android: sin rebote no hay jalón para recargar.
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        // El encabezado es un sliver de alto fijo y no uno de caja: el control
        // de recarga solo recibe el jalón si lo precede un sliver así.
        SliverPersistentHeader(
          delegate: _EncabezadoInicio(
            alto:
                2 * AppEspacio.s +
                math.max(
                  AppMedida.logoInicio,
                  MediaQuery.textScalerOf(context).scale(
                    tema.textTheme.headlineMedium!.fontSize! *
                        tema.textTheme.headlineMedium!.height!,
                  ),
                ),
            hijo: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppEspacio.base,
                vertical: AppEspacio.s,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'UPSGlam',
                      style: tema.textTheme.headlineMedium,
                    ),
                  ),
                  SvgPicture.asset(
                    tema.extension<AppMarca>()!.logoSobrePagina,
                    width: AppMedida.logoInicio,
                    semanticsLabel: 'UPSGlam',
                  ),
                ],
              ),
            ),
          ),
        ),
        // Jalar hacia abajo en el tope recarga Inicio, solo aquí. La lista
        // baja mientras dura la recarga.
        CupertinoSliverRefreshControl(
          refreshTriggerPullDistance: AppMedida.recargaDisparo,
          refreshIndicatorExtent: AppMedida.recargaEspacio,
          onRefresh: inicio.recargarDeslizando,
          builder: (_, modo, jalado, _, _) =>
              IndicadorRecarga(modo: modo, jalado: jalado),
        ),
        // Se construyen solo las que se ven; la siguiente página se pide
        // a 3 publicaciones del final.
        ListaPaginada<Publicacion>(
          enSliver: true,
          control: inicio.control,
          cargarPagina: inicio.pagina,
          id: (p) => p.id,
          cargando: (_) => const _TarjetasCargando(),
          vacia: (_) => EstadoVacio(
            mensaje: 'Aún no hay publicaciones. Comparte la primera.',
            accion: 'Tomar una foto',
            alPulsar: () => context.push(Rutas.camara),
          ),
          fallo: (_, reintentar) => EstadoVacio(
            mensaje: 'No se pudieron cargar las publicaciones',
            accion: 'Reintentar',
            alPulsar: reintentar,
          ),
          construir: (context, original) {
            final p = inicio.visible(original);
            return Padding(
              padding: const EdgeInsets.only(bottom: AppEspacio.l),
              child: TarjetaPublicacion(
                key: ValueKey(p.id),
                publicacion: p,
                // Lo mío lleva a la pestaña Perfil; lo de otros, a su
                // perfil.
                alPulsarAutor: inicio.esMia(p)
                    ? () => context.go(Rutas.perfil)
                    : () => _abrir(context, Rutas.usuario(p.autor.id)),
                loSigo: inicio.loSigo(p),
                alPulsarSeguir: () => inicio.seguir(p.autor.id),
                alPulsarMeGusta: () => inicio.alternarMeGusta(p),
                alPulsarComentarios: () => _comentarios(context, p),
              ),
            );
          },
        ),
        SliverToBoxAdapter(
          // Para que el menú flotante no tape lo último.
          child: SizedBox(height: MediaQuery.paddingOf(context).bottom),
        ),
      ],
    );
  }
}

/// El encabezado de Inicio: sube con la lista y no se queda fijo.
class _EncabezadoInicio extends SliverPersistentHeaderDelegate {
  const _EncabezadoInicio({required this.alto, required this.hijo});

  final double alto;
  final Widget hijo;

  @override
  double get maxExtent => alto;

  @override
  double get minExtent => alto;

  @override
  Widget build(BuildContext context, double desplazado, bool solapa) => hijo;

  @override
  bool shouldRebuild(_EncabezadoInicio anterior) => true;
}

/// Bloques grises con la forma de las tarjetas mientras llega la primera
/// página.
class _TarjetasCargando extends StatelessWidget {
  const _TarjetasCargando();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      TarjetaPublicacion.cargando(),
      SizedBox(height: AppEspacio.l),
      TarjetaPublicacion.cargando(),
    ],
  );
}
