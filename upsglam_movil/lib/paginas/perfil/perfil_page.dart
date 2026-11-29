import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:upsglam_movil/componentes/cabecera_perfil.dart';
import 'package:upsglam_movil/modelos/foto_historial.dart';
import 'package:upsglam_movil/componentes/cuadricula_publicaciones.dart';
import 'package:upsglam_movil/componentes/estado_vacio.dart';
import 'package:upsglam_movil/componentes/lista_paginada.dart';
import 'package:upsglam_movil/rutas/rutas.dart';
import 'package:upsglam_movil/tema/app_theme.dart';
import 'package:upsglam_movil/paginas/perfil/componentes/cabecera_cargando.dart';
import 'package:upsglam_movil/paginas/perfil/componentes/fila_historial.dart';
import 'package:upsglam_movil/paginas/perfil/componentes/fila_historial_cargando.dart';
import 'package:upsglam_movil/paginas/perfil/componentes/insignia_privada.dart';
import 'package:upsglam_movil/paginas/perfil/componentes/barra_pestanas.dart';
import 'package:upsglam_movil/paginas/perfil/componentes/titulo_perfil.dart';
import 'package:upsglam_movil/paginas/perfil/historial_controller.dart';
import 'package:upsglam_movil/paginas/perfil/perfil_controller.dart';

class PerfilPage extends StatelessWidget {
  const PerfilPage({super.key});

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ChangeNotifierProvider(
        create: (_) => PerfilController(context.read(), context.read()),
      ),
      ChangeNotifierProvider(
        create: (_) => HistorialController(context.read()),
      ),
    ],
    child: const _PerfilVista(),
  );
}

class _PerfilVista extends StatefulWidget {
  const _PerfilVista();

  @override
  State<_PerfilVista> createState() => _PerfilVistaState();
}

class _PerfilVistaState extends State<_PerfilVista>
    with SingleTickerProviderStateMixin {
  late final _pestanas = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _pestanas.dispose();
    super.dispose();
  }

  /// Configuración y la publicación pueden cambiar el perfil. Las
  /// publicaciones se vuelven a pedir solas cuando el repositorio avisa de un
  /// cambio, y cada pestaña se pide de nuevo al aparecer.
  Future<void> _abrir(String ruta) async {
    final perfil = context.read<PerfilController>();
    await context.push(ruta);
    if (mounted) await perfil.cargar();
  }

  /// Si el detalle pide un filtro de nuevo, el repositorio avisa y el
  /// historial se recarga solo.
  Future<void> _abrirDetalle(String ruta) => context.push(ruta);

  @override
  Widget build(BuildContext context) {
    final perfil = context.watch<PerfilController>();
    final datos = perfil.perfil;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: perfil.fallo
            ? EstadoVacio(
                mensaje: 'No se pudo cargar tu perfil',
                accion: 'Reintentar',
                alPulsar: perfil.cargar,
              )
            : GestureDetector(
                // Sobre la cabecera también se cambia de pestaña deslizando:
                // de derecha a izquierda va a Historial y al revés vuelve.
                onHorizontalDragEnd: _deslizar,
                child: NestedScrollView(
                  headerSliverBuilder: (context, _) => [
                    SliverToBoxAdapter(
                      child: TituloPerfil(
                        titulo: datos?.usuario ?? '',
                        alPulsarAjustes: () => _abrir(Rutas.configuracion),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppEspacio.base,
                        AppEspacio.xs,
                        AppEspacio.base,
                        AppEspacio.base,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: datos == null
                            ? const CabeceraCargando()
                            : CabeceraPerfil(
                                perfil: datos,
                                mostrarUsuario: false,
                                alPulsarSeguidores: () =>
                                    _abrir(Rutas.seguidores),
                              ),
                      ),
                    ),
                    SliverOverlapAbsorber(
                      handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                        context,
                      ),
                      sliver: SliverPersistentHeader(
                        pinned: true,
                        delegate: BarraPestanas(
                          TabBar(
                            controller: _pestanas,
                            tabs: const [
                              Tab(text: 'Publicaciones'),
                              Tab(text: 'Historial'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                  // Se pasa de una pestaña a otra arrastrando con el dedo.
                  body: TabBarView(
                    controller: _pestanas,
                    children: [
                      _Pestana(
                        nombre: 'publicaciones',
                        contenido: _publicaciones(perfil),
                      ),
                      _Pestana(
                        nombre: 'historial',
                        contenido: _historial(context),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  void _deslizar(DragEndDetails fin) {
    final velocidad = fin.primaryVelocity ?? 0;
    if (velocidad.abs() < kMinFlingVelocity) return;
    final destino = velocidad < 0 ? 1 : 0;
    if (destino != _pestanas.index) _pestanas.animateTo(destino);
  }

  List<Widget> _publicaciones(PerfilController perfil) => [
    const SliverToBoxAdapter(
      child: SizedBox(height: AppMedida.separacionCelda),
    ),
    CuadriculaPublicaciones(
      control: perfil.control,
      cargarPagina: perfil.pagina,
      alPulsar: (p) => _abrir(Rutas.publicacion(p.id)),
      encima: (p) =>
          p.privada ? const InsigniaPrivada() : const SizedBox.shrink(),
      vacia: (_) => EstadoVacio(
        mensaje: 'Aún no tienes publicaciones',
        accion: 'Tomar una foto',
        alPulsar: () => context.push(Rutas.camara),
      ),
      fallo: (_, reintentar) => EstadoVacio(
        mensaje: 'No se pudieron cargar tus publicaciones',
        accion: 'Reintentar',
        alPulsar: reintentar,
      ),
    ),
  ];

  List<Widget> _historial(BuildContext context) {
    final historial = context.read<HistorialController>();
    return [
      const SliverToBoxAdapter(child: SizedBox(height: AppEspacio.s)),
      ListaPaginada<FotoHistorial>(
        enSliver: true,
        control: historial.control,
        cargarPagina: historial.pagina,
        id: (f) => f.originalClave,
        cargando: (_) => Column(
          children: [for (var i = 0; i < 4; i++) const FilaHistorialCargando()],
        ),
        vacia: (_) => const EstadoVacio(
          mensaje: 'Aquí verás las fotos a las que les pongas un filtro',
        ),
        fallo: (_, reintentar) => EstadoVacio(
          mensaje: 'No se pudo cargar tu historial',
          accion: 'Reintentar',
          alPulsar: reintentar,
        ),
        construir: (context, f) => FilaHistorial(
          foto: f,
          // La página de la foto abre en el filtro más reciente.
          alPulsar: () =>
              _abrirDetalle(Rutas.historialDetalle(f.procesamientos.first.id)),
        ),
      ),
    ];
  }
}

/// Contenido de una pestaña: se desplaza por su cuenta bajo las pestañas
/// fijas. No se actualiza deslizando: ya se recarga al volver o al cambiar
/// de pestaña.
class _Pestana extends StatelessWidget {
  const _Pestana({required this.nombre, required this.contenido});

  final String nombre;
  final List<Widget> contenido;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    // Cada pestaña recuerda hasta dónde se bajó.
    key: PageStorageKey(nombre),
    slivers: [
      SliverOverlapInjector(
        handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
      ),
      ...contenido,
      SliverToBoxAdapter(
        // Para que el menú flotante no tape lo último.
        child: SizedBox(height: MediaQuery.paddingOf(context).bottom),
      ),
    ],
  );
}
