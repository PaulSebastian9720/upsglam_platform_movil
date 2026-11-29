import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/componentes/lista_paginada.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/modelos/foto_historial.dart';
import 'package:upsglam_movil/repositorios/procesamiento_repositorio.dart';

/// La lista de la pestaña Historial del perfil. La lista misma la guarda
/// `ListaPaginada`; aquí se pide cada página y se decide cuándo volver a
/// empezar.
class HistorialController extends ChangeNotifier {
  HistorialController(this._procesamientos) {
    _procesamientos.cambios.addListener(recargar);
  }

  final ProcesamientoRepositorio _procesamientos;

  /// Le dice a la lista que vuelva a pedir la primera página.
  final control = ControlListaPaginada();

  /// Una página del historial agrupado por foto, de la más reciente a la más
  /// antigua. El cursor es nulo en la primera.
  Future<Pagina<FotoHistorial>> pagina(String? cursor) =>
      _procesamientos.historialFotos(cursor: cursor);

  /// Vuelve a pedir el historial desde el principio, por ejemplo cuando se
  /// aplicó un filtro nuevo.
  void recargar() => control.recargar();

  @override
  void dispose() {
    _procesamientos.cambios.removeListener(recargar);
    super.dispose();
  }
}
