import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:upsglam_movil/componentes/estado_vacio.dart';
import 'package:upsglam_movil/componentes/lista_paginada.dart';
import 'package:upsglam_movil/modelos/comentario.dart';
import 'package:upsglam_movil/tema/app_theme.dart';
import 'package:upsglam_movil/paginas/comentarios/comentarios_controller.dart';
import 'package:upsglam_movil/paginas/comentarios/componentes/cabecera_hoja.dart';
import 'package:upsglam_movil/paginas/comentarios/componentes/campo_comentario.dart';
import 'package:upsglam_movil/paginas/comentarios/componentes/fila_comentario.dart';

/// Hoja de comentarios de una publicación. Se abre desde Inicio y desde Ver
/// publicación.
class ComentariosPage extends StatelessWidget {
  const ComentariosPage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => ComentariosController(context.read(), id),
    child: const _ComentariosVista(),
  );
}

class _ComentariosVista extends StatefulWidget {
  const _ComentariosVista();

  @override
  State<_ComentariosVista> createState() => _ComentariosVistaState();
}

class _ComentariosVistaState extends State<_ComentariosVista> {
  ScrollController? _lista;

  /// Tras publicar, baja hasta el comentario nuevo, que es el último. Si el
  /// servidor lo rechaza, el texto se conserva y el campo muestra el aviso.
  Future<bool> _enviar(String texto) async {
    final publicado = await context.read<ComentariosController>().enviar(texto);
    if (publicado) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final lista = _lista;
        if (lista == null || !lista.hasClients) return;
        lista.animateTo(
          lista.position.maxScrollExtent,
          duration: kThemeAnimationDuration,
          curve: Curves.easeOut,
        );
      });
    }
    return publicado;
  }

  @override
  Widget build(BuildContext context) {
    final control = context.watch<ComentariosController>();
    final alFinal = control.alFinal;
    // Los comentarios que llegan sin una página se muestran al final de la
    // lista. Con la primera página vacía, ella ocupa todo el espacio libre y
    // los dejaría fuera de la pantalla, así que van antes; la clave conserva
    // el estado de la lista al cambiar de lugar.
    final nuevos = SliverList.builder(
      key: const ValueKey('nuevos'),
      itemCount: alFinal.length,
      itemBuilder: (_, i) => _Fila(comentario: alFinal[i]),
    );
    return Padding(
      // El campo de escribir sube con el teclado.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 1,
        snap: true,
        snapSizes: const [0.7],
        builder: (context, desplazar) {
          _lista = desplazar;
          return Column(
            children: [
              Expanded(
                child: CustomScrollView(
                  controller: desplazar,
                  slivers: [
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: CabeceraHoja(
                        titulo: 'Comentarios',
                        alCerrar: () => Navigator.maybePop(context),
                      ),
                    ),
                    // Antes de la lista: con cero elementos ella ocupa el resto
                    // del espacio y dejaría este aviso fuera de la pantalla.
                    if (control.sinComentarios)
                      const SliverToBoxAdapter(
                        key: ValueKey('vacio'),
                        child: EstadoVacio(
                          mensaje:
                              'Aún no hay comentarios. Escribe el primero.',
                        ),
                      ),
                    if (control.primeraVacia) nuevos,
                    ListaPaginada<Comentario>(
                      key: const ValueKey('lista'),
                      enSliver: true,
                      control: control.control,
                      cargarPagina: control.pagina,
                      id: (c) => c.id,
                      cargando: (_) => const Padding(
                        padding: EdgeInsets.all(AppEspacio.xl),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                      // El aviso de lista vacía lo decide el controlador, que
                      // descuenta los comentarios eliminados y cuenta los que
                      // llegan en tiempo real.
                      vacia: (_) => const SizedBox.shrink(),
                      fallo: (_, reintentar) => EstadoVacio(
                        mensaje: 'No se pudieron cargar los comentarios',
                        accion: 'Reintentar',
                        alPulsar: reintentar,
                      ),
                      construir: (_, c) => control.eliminado(c)
                          ? const SizedBox.shrink()
                          : _Fila(comentario: c),
                    ),
                    if (!control.primeraVacia) nuevos,
                  ],
                ),
              ),
              CampoComentario(
                enviando: control.enviando,
                alEnviar: _enviar,
                error: control.falloEnvio
                    ? 'No se pudo enviar el comentario'
                    : null,
                alEditar: control.limpiarFallo,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Un comentario con el espacio que lo separa del siguiente.
class _Fila extends StatelessWidget {
  const _Fila({required this.comentario});

  final Comentario comentario;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppEspacio.base,
      AppEspacio.base,
      AppEspacio.base,
      0,
    ),
    child: FilaComentario(comentario: comentario),
  );
}
