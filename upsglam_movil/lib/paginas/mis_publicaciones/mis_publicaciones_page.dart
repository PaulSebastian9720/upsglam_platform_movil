import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:upsglam_movil/componentes/cuadricula_publicaciones.dart';
import 'package:upsglam_movil/componentes/encabezado_pagina.dart';
import 'package:upsglam_movil/componentes/estado_vacio.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';
import 'package:upsglam_movil/repositorios/perfil_repositorio.dart';
import 'package:upsglam_movil/repositorios/publicaciones_repositorio.dart';
import 'package:upsglam_movil/rutas/rutas.dart';
import 'package:upsglam_movil/tema/app_theme.dart';
import 'package:upsglam_movil/paginas/mis_publicaciones/componentes/acciones_celda.dart';
import 'package:upsglam_movil/paginas/mis_publicaciones/mis_publicaciones_controller.dart';

class MisPublicacionesPage extends StatelessWidget {
  const MisPublicacionesPage({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => MisPublicacionesController(
      context.read<PerfilRepositorio>(),
      context.read<PublicacionesRepositorio>(),
    ),
    child: const _MisPublicacionesVista(),
  );
}

class _MisPublicacionesVista extends StatelessWidget {
  const _MisPublicacionesVista();

  /// Si se edita o se elimina, el repositorio avisa y la lista se vuelve a
  /// pedir sola.
  void _editar(BuildContext context, Publicacion publicacion) =>
      context.push(Rutas.editarPublicacion(publicacion.id));

  @override
  Widget build(BuildContext context) {
    final controlador = context.watch<MisPublicacionesController>();
    final Widget contenido = CustomScrollView(
      slivers: [
        CuadriculaPublicaciones(
          control: controlador.control,
          cargarPagina: controlador.pagina,
          visible: controlador.visible,
          alPulsar: (p) => _editar(context, p),
          encima: (p) => AccionesCelda(
            publicacion: p,
            alCambiarPrivacidad: () => controlador.alternarPrivacidad(p),
          ),
          vacia: (_) =>
              const EstadoVacio(mensaje: 'Aún no tienes publicaciones'),
          fallo: (_, reintentar) => EstadoVacio(
            mensaje: 'No pudimos cargar tus publicaciones',
            accion: 'Reintentar',
            alPulsar: reintentar,
          ),
        ),
        SliverSafeArea(
          top: false,
          sliver: const SliverToBoxAdapter(
            child: SizedBox(height: AppEspacio.base),
          ),
        ),
      ],
    );
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.all(AppEspacio.base),
              child: EncabezadoPagina(titulo: 'Mis publicaciones'),
            ),
            Expanded(child: contenido),
          ],
        ),
      ),
    );
  }
}
