import 'dart:async';

import 'package:flutter/material.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/tema/app_theme.dart';

/// Lista que pide sus páginas por cursor a medida que se llega al final. Es
/// la única forma de usar `infinite_scroll_pagination`: las páginas no la
/// importan.
///
/// - Nunca pide dos páginas a la vez: mientras una está en curso, las demás
///   solicitudes se ignoran.
/// - Descarta los elementos cuyo id ya se mostró.
/// - Si una página falla, conserva lo cargado y ofrece reintentar esa página.
///
/// Con [enSliver] se usa dentro de un `CustomScrollView`, junto a otros
/// slivers, en vez de ocupar su propio desplazamiento. Con [cuadricula] los
/// elementos se acomodan en una cuadrícula en vez de en filas; solo es
/// posible dentro de un sliver.
class ListaPaginada<T> extends StatefulWidget {
  const ListaPaginada({
    super.key,
    required this.cargarPagina,
    required this.id,
    required this.construir,
    required this.cargando,
    required this.vacia,
    required this.fallo,
    this.relleno,
    this.enSliver = false,
    this.cuadricula,
    this.control,
  }) : assert(
         cuadricula == null || enSliver,
         'La cuadrícula solo existe como sliver',
       );

  /// Pide la página que sigue a [cursor]; el cursor es nulo en la primera.
  final Future<Pagina<T>> Function(String? cursor) cargarPagina;

  /// Identificador de un elemento, para descartar los repetidos.
  final String Function(T elemento) id;

  final Widget Function(BuildContext context, T elemento) construir;

  /// Se muestra mientras llega la primera página.
  final WidgetBuilder cargando;

  /// Se muestra si la primera página no trae elementos.
  final WidgetBuilder vacia;

  /// Se muestra si falla la primera página; recibe cómo reintentar.
  final Widget Function(BuildContext context, VoidCallback reintentar) fallo;

  final EdgeInsetsGeometry? relleno;

  /// Se construye como un sliver para ponerlo dentro de un
  /// `CustomScrollView`.
  final bool enSliver;

  /// Cómo se reparten los elementos en una cuadrícula. Los avisos de página
  /// nueva ocupan todo el ancho, debajo de las celdas.
  final SliverGridDelegate? cuadricula;

  /// Permite volver a pedir la lista desde la primera página.
  final ControlListaPaginada? control;

  @override
  State<ListaPaginada<T>> createState() => _ListaPaginadaState<T>();
}

/// Manda a una [ListaPaginada] volver a pedir su primera página. Mientras
/// la lista no esté en pantalla, no hace nada.
class ControlListaPaginada {
  Future<void> Function()? _recargar;

  /// Descarta lo cargado y los cursores y pide la primera página otra vez. El
  /// futuro termina cuando la primera página llega o falla; también si la
  /// lista se cierra o se vuelve a recargar antes, y de inmediato si la lista
  /// no está en pantalla.
  Future<void> recargar() => _recargar?.call() ?? Future<void>.value();
}

class _ListaPaginadaState<T> extends State<ListaPaginada<T>> {
  /// La clave de la primera página es vacía porque una clave nula significa
  /// "no hay más páginas" para la biblioteca.
  static const _primera = '';

  late final PagingController<String, T> _control = PagingController(
    getNextPageKey: (estado) =>
        estado.keys == null ? _primera : (_hayMas ? _cursor : null),
    fetchPage: _pedir,
  );

  final _vistos = <String>{};
  String? _cursor;
  bool _hayMas = true;

  @override
  void initState() {
    super.initState();
    widget.control?._recargar = _recargar;
  }

  @override
  void didUpdateWidget(ListaPaginada<T> anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.control != widget.control) {
      anterior.control?._recargar = null;
      widget.control?._recargar = _recargar;
    }
  }

  @override
  void dispose() {
    widget.control?._recargar = null;
    _terminarRecarga();
    _control.dispose();
    super.dispose();
  }

  /// Cambia con cada recarga, para ignorar una página que llega tarde.
  int _generacion = 0;

  /// Espera de quien pidió la última recarga, hasta que llega su primera
  /// página.
  Completer<void>? _recargando;

  Future<void> _recargar() {
    _terminarRecarga(); // la recarga anterior ya no tiene nada que esperar
    _generacion++;
    _vistos.clear();
    _cursor = null;
    _hayMas = true;
    final espera = _recargando = Completer<void>();
    _control.addListener(_alCambiarLista);
    _control.refresh();
    return espera.future;
  }

  /// La primera página de la recarga llegó o falló: el estado ya trae las
  /// páginas o el error, y no está pidiendo otra.
  void _alCambiarLista() {
    final estado = _control.value;
    if (!estado.isLoading && (estado.pages != null || estado.error != null)) {
      _terminarRecarga();
    }
  }

  void _terminarRecarga() {
    _control.removeListener(_alCambiarLista);
    final espera = _recargando;
    _recargando = null;
    if (espera != null && !espera.isCompleted) espera.complete();
  }

  /// La biblioteca no llama a esta función mientras haya otra página en
  /// curso, así que las páginas se piden de una en una. Si una página solo
  /// trae elementos repetidos, se pide la siguiente en la misma operación.
  Future<List<T>> _pedir(String clave) async {
    var cursor = clave == _primera ? null : clave;
    final generacion = _generacion;
    while (true) {
      final pagina = await widget.cargarPagina(cursor);
      // Si se recargó mientras llegaba, la biblioteca ya descartó esta
      // página: no debe tocar lo que se anotó para la lista nueva.
      if (generacion != _generacion) return const [];
      _cursor = pagina.siguienteCursor;
      // Un cursor igual al que se acaba de usar no avanzaría nunca.
      _hayMas =
          pagina.hayMas &&
          pagina.siguienteCursor != null &&
          pagina.siguienteCursor != cursor;
      final nuevos = [
        for (final e in pagina.elementos)
          if (_vistos.add(widget.id(e))) e,
      ];
      if (nuevos.isNotEmpty || !_hayMas) return nuevos;
      cursor = _cursor;
    }
  }

  @override
  Widget build(BuildContext context) {
    final delegado = PagedChildBuilderDelegate<T>(
      itemBuilder: (context, elemento, _) =>
          widget.construir(context, elemento),
      firstPageProgressIndicatorBuilder: widget.cargando,
      firstPageErrorIndicatorBuilder: (context) =>
          widget.fallo(context, _control.fetchNextPage),
      noItemsFoundIndicatorBuilder: widget.vacia,
      newPageProgressIndicatorBuilder: (_) => const Padding(
        padding: EdgeInsets.all(AppEspacio.base),
        child: Center(child: CircularProgressIndicator()),
      ),
      newPageErrorIndicatorBuilder: (_) => Center(
        child: TextButton(
          onPressed: _control.fetchNextPage,
          child: const Text('Reintentar'),
        ),
      ),
    );
    return PagingListener<String, T>(
      controller: _control,
      builder: (context, estado, pedir) => widget.cuadricula != null
          ? PagedSliverGrid<String, T>(
              state: estado,
              fetchNextPage: pedir,
              builderDelegate: delegado,
              gridDelegate: widget.cuadricula!,
              showNewPageProgressIndicatorAsGridChild: false,
              showNewPageErrorIndicatorAsGridChild: false,
            )
          : widget.enSliver
          ? PagedSliverList<String, T>(
              state: estado,
              fetchNextPage: pedir,
              builderDelegate: delegado,
            )
          : PagedListView<String, T>(
              state: estado,
              fetchNextPage: pedir,
              padding: widget.relleno,
              builderDelegate: delegado,
            ),
    );
  }
}
