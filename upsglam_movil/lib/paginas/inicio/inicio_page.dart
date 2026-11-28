import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:upsglam_movil/componentes/estado_vacio.dart';
import 'package:upsglam_movil/componentes/lista_paginada.dart';
import 'package:upsglam_movil/componentes/tarjeta_publicacion.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';
import 'package:upsglam_movil/rutas/rutas.dart';
import 'package:upsglam_movil/tema/app_theme.dart';
import 'package:upsglam_movil/paginas/inicio/inicio_controller.dart';

class InicioPage extends StatelessWidget {
  const InicioPage({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) =>
        InicioController(context.read(), context.read(), context.read()),
    child: const _InicioVista(),
  );
}

class _InicioVista extends StatelessWidget {
  const _InicioVista();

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
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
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
        ),
      ),
    );
  }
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
