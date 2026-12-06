import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/autor.dart';
import 'package:upsglam_movil/modelos/cambio_publicacion.dart';
import 'package:upsglam_movil/modelos/comentario.dart';
import 'package:upsglam_movil/modelos/estado_me_gusta.dart';
import 'package:upsglam_movil/modelos/evento_tiempo_real.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/foto_historial.dart';
import 'package:upsglam_movil/modelos/metricas_gpu.dart';
import 'package:upsglam_movil/modelos/nivel_filtro.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/modelos/perfil.dart';
import 'package:upsglam_movil/modelos/procesamiento.dart';
import 'package:upsglam_movil/modelos/publicacion.dart';
import 'package:upsglam_movil/repositorios/comentarios_repositorio.dart';
import 'package:upsglam_movil/repositorios/procesamiento_repositorio.dart';
import 'package:upsglam_movil/repositorios/perfil_repositorio.dart';
import 'package:upsglam_movil/repositorios/publicaciones_repositorio.dart';
import 'package:upsglam_movil/repositorios/seguidos_repositorio.dart';

const perfilPropio = Perfil(
  id: 'yo-id',
  usuario: 'ana_p',
  nombre: 'Ana Paz',
  correo: 'ana@correo.com',
);

/// Perfiles en memoria para las pruebas de páginas y controladores.
class PerfilesFalsos implements PerfilRepositorio {
  PerfilesFalsos({Perfil? propio, Map<String, Perfil>? otros})
    : propio = propio ?? perfilPropio,
      otros = otros ?? {};

  Perfil propio;
  final Map<String, Perfil> otros;

  /// Si no es nulo, toda llamada falla con él.
  FalloApi? fallo;
  Completer<void>? espera;
  final avatares = <Foto>[];
  final cambios = <Map<String, String>>[];

  @override
  String get miId => propio.id;

  final _guardado = ValueNotifier<Perfil?>(null);

  @override
  ValueListenable<Perfil?> get perfilGuardado => _guardado;

  @override
  void olvidar() => _guardado.value = null;

  @override
  Future<Perfil> miPerfil() async {
    await espera?.future;
    if (fallo != null) throw fallo!;
    return _guardado.value = propio;
  }

  @override
  Future<Perfil> perfil(String id) async {
    await espera?.future;
    if (fallo != null) throw fallo!;
    if (id == miId) return propio;
    return otros[id] ?? (throw const FalloApi(estado: 404));
  }

  @override
  Future<Perfil> actualizar({
    required String nombre,
    required String descripcion,
  }) async {
    cambios.add({'nombre': nombre, 'descripcion': descripcion});
    await espera?.future;
    if (fallo != null) throw fallo!;
    return propio = propio.copyWith(nombre: nombre, descripcion: descripcion);
  }

  @override
  Future<Perfil> cambiarAvatar(Foto foto) async {
    avatares.add(foto);
    await espera?.future;
    if (fallo != null) throw fallo!;
    return propio = Perfil(
      id: propio.id,
      usuario: propio.usuario,
      nombre: propio.nombre,
      correo: propio.correo,
      descripcion: propio.descripcion,
      avatar: 'http://servidor/avatares/${avatares.length}.webp',
    );
  }
}

/// Seguimientos en memoria para las pruebas de páginas y controladores.
class SeguidosFalsos implements SeguidosRepositorio {
  SeguidosFalsos({List<Perfil>? seguidores, List<Perfil>? seguidos})
    : seguidoresLista = seguidores ?? [],
      seguidosLista = seguidos ?? [];

  final List<Perfil> seguidoresLista;
  final List<Perfil> seguidosLista;

  /// Si no es nulo, seguir y dejar de seguir fallan con él.
  FalloApi? fallo;
  Completer<void>? espera;
  final llamadas = <String>[];

  @override
  Listenable get cambios => _cambios;
  final _cambios = _Aviso();

  @override
  Future<Pagina<Perfil>> seguidores({String? cursor, int? limite}) async {
    llamadas.add('seguidores:$cursor');
    return _pagina(seguidoresLista, cursor, limite ?? 20);
  }

  @override
  Future<Pagina<Perfil>> seguidos({String? cursor, int? limite}) async {
    llamadas.add('seguidos:$cursor');
    return _pagina(seguidosLista, cursor, limite ?? 20);
  }

  @override
  Future<List<Perfil>> todosLosSeguidos() async => List.of(seguidosLista);

  Pagina<Perfil> _pagina(List<Perfil> lista, String? cursor, int limite) {
    final desde = cursor == null ? 0 : int.parse(cursor);
    final hasta = (desde + limite).clamp(0, lista.length);
    return Pagina(
      elementos: lista.sublist(desde, hasta),
      siguienteCursor: hasta < lista.length ? '$hasta' : null,
      hayMas: hasta < lista.length,
    );
  }

  @override
  Future<Perfil> seguir(String id) => _cambiar(id, seguir: true);

  @override
  Future<Perfil> dejarDeSeguir(String id) => _cambiar(id, seguir: false);

  Future<Perfil> _cambiar(String id, {required bool seguir}) async {
    llamadas.add('${seguir ? 'seguir' : 'dejar'}:$id');
    await espera?.future;
    if (fallo != null) throw fallo!;
    final todos = [...seguidoresLista, ...seguidosLista];
    final actual = todos.firstWhere((p) => p.id == id);
    return actual.copyWith(
      loSigo: seguir,
      seguidores:
          actual.seguidores + (seguir == actual.loSigo ? 0 : (seguir ? 1 : -1)),
    );
  }
}

/// Un procesamiento terminado, con las direcciones que entrega el backend.
Procesamiento procesamientoLista(
  String id, {
  Filtro filtro = Filtro.ups,
  DateTime? creado,
  String? publicacionId,
  NivelFiltro? nivel,
  Map<String, Object?> parametros = const {},

  /// Ruta del original: dos procesamientos con la misma son de la misma foto.
  String? originalClave,
}) => Procesamiento(
  id: id,
  filtro: filtro,
  parametros: {
    ...parametros,
    if (nivel != null) filtro.parametro!: nivel.valor,
  },
  estado: EstadoProcesamiento.lista,
  publicacionId: publicacionId,
  creado: creado ?? DateTime(2026, 11, 28, 10),
  original: 'http://servidor/o/${originalClave ?? id}.webp?firma=1',
  originalClave: originalClave ?? 'originales/yo-id/$id.webp',
  resultado: 'http://servidor/r/$id.jpg?firma=1',
  resultadoClave: 'resultados/yo-id/$id.jpg',
);

/// Un nivel de ejemplo de cada filtro con niveles: el del medio de la fila.
final nivelMedia = Filtro.media.niveles[1];
final nivelNitidez = Filtro.nitidez.niveles[2];
final nivelLaplaciano = Filtro.laplaciano.niveles[2];
final nivelRelieve = Filtro.relieve.niveles[2];
final nivelCromatica = Filtro.cromatica.niveles[1];

/// Un procesamiento que el servidor no pudo terminar.
Procesamiento procesamientoFallo(
  String id, {
  Filtro filtro = Filtro.media,
  String? originalClave,
}) => Procesamiento(
  id: id,
  filtro: filtro,
  estado: EstadoProcesamiento.fallo,
  creado: DateTime(2026, 11, 28, 9),
  original: 'http://servidor/o/${originalClave ?? id}.webp?firma=1',
  originalClave: originalClave ?? 'originales/yo-id/$id.webp',
  error: 'cola_llena',
);

/// Procesamientos y historial en memoria para las pruebas de páginas y
/// controladores.
class ProcesamientosFalsos implements ProcesamientoRepositorio {
  ProcesamientosFalsos({List<Procesamiento>? historial})
    : historialLista = historial ?? [];

  final List<Procesamiento> historialLista;

  /// Si no es nulo, aplicar y las lecturas fallan con él; con
  /// [fallosPendientes] solo falla aplicar, esas primeras veces.
  FalloApi? fallo;
  int? fallosPendientes;

  /// Si no es nulo, aplicar falla con él, como un error que no es de la API.
  Object? errorInesperado;

  /// Si no es nulo, el guardado falla con él.
  Object? falloGuardado;
  Completer<void>? espera;

  /// Cada solicitud de aplicar, con la foto que subió o el procesamiento de
  /// origen que indicó.
  final peticiones = <({String? ruta, String? originalDe, Filtro filtro})>[];

  /// El valor del nivel que envió cada solicitud de [peticiones], en el mismo
  /// orden; nulo si no envió ninguno.
  final niveles = <String?>[];

  /// Las solicitudes con su foto subida (nula si se indicó un origen).
  List<({String? ruta, Filtro filtro})> get aplicados => [
    for (final p in peticiones) (ruta: p.ruta, filtro: p.filtro),
  ];

  final guardados = <String>[];
  final reintentados = <String>[];
  final paginas = <String?>[];
  int _siguiente = 0;
  final _cambios = _Aviso();

  @override
  Listenable get cambios => _cambios;

  @override
  Future<Procesamiento> aplicar({
    String? ruta,
    String? originalDe,
    required Filtro filtro,
    NivelFiltro? nivel,
  }) async {
    peticiones.add((ruta: ruta, originalDe: originalDe, filtro: filtro));
    niveles.add(nivel?.valor);
    try {
      await espera?.future;
      if (errorInesperado != null) throw errorInesperado!;
      if (fallo != null && (fallosPendientes ?? 1) > 0) {
        if (fallosPendientes != null) fallosPendientes = fallosPendientes! - 1;
        throw fallo!;
      }
      // Como el servidor: el origen debe ser uno propio y terminado.
      if (originalDe != null &&
          !historialLista.any(
            (p) => p.id == originalDe && p.estado == EstadoProcesamiento.lista,
          )) {
        throw const FalloApi(estado: 404, codigo: 'no_encontrado');
      }
      var nuevo = procesamientoLista(
        'n${++_siguiente}',
        filtro: filtro,
        nivel: nivel,
      );
      // Un filtro pedido sobre otro comparte su foto original.
      if (originalDe != null) {
        final origen = historialLista.firstWhere((p) => p.id == originalDe);
        nuevo = nuevo.conOriginal(
          original: origen.original,
          clave: origen.originalClave,
        );
      }
      historialLista.insert(0, nuevo);
      return nuevo;
    } finally {
      _cambios.avisar();
    }
  }

  /// La ficha técnica de GPU de cada procesamiento, por id. Sin entrada, el
  /// procesamiento llega sin métricas.
  final metricasPorId = <String, MetricasGpu>{};

  /// Cada petición de la foto de un procesamiento (`GET .../foto`).
  final fotosPedidas = <String>[];

  /// Las fotos del historial: los procesamientos con el mismo original,
  /// del más nuevo al más antiguo. [historialLista] va del más nuevo al más
  /// antiguo.
  List<FotoHistorial> get _fotos {
    final porClave = <String, List<Procesamiento>>{};
    for (final p in historialLista) {
      porClave.putIfAbsent(p.originalClave ?? p.id, () => []).add(p);
    }
    return [
      for (final e in porClave.entries)
        FotoHistorial(
          originalClave: e.key,
          original: e.value.first.original,
          creado: e.value.first.creado,
          procesamientos: e.value,
        ),
    ];
  }

  @override
  Future<Pagina<FotoHistorial>> historialFotos({
    String? cursor,
    int? limite,
  }) async {
    paginas.add(cursor);
    await espera?.future;
    if (fallo != null) throw fallo!;
    final fotos = _fotos;
    final tamano = limite ?? 10;
    final desde = cursor == null ? 0 : int.parse(cursor);
    final hasta = (desde + tamano).clamp(0, fotos.length);
    return Pagina(
      elementos: fotos.sublist(desde, hasta),
      siguienteCursor: hasta < fotos.length ? '$hasta' : null,
      hayMas: hasta < fotos.length,
    );
  }

  @override
  Future<FotoHistorial> foto(String id) async {
    fotosPedidas.add(id);
    await espera?.future;
    if (fallo != null) throw fallo!;
    final foto = _fotos.firstWhere(
      (f) => f.procesamientos.any((p) => p.id == id),
      orElse: () => throw const FalloApi(estado: 404, codigo: 'no_encontrado'),
    );
    return FotoHistorial(
      originalClave: foto.originalClave,
      original: foto.original,
      creado: foto.creado,
      procesamientos: [
        for (final p in foto.procesamientos)
          if (metricasPorId[p.id] case final m?)
            Procesamiento(
              id: p.id,
              filtro: p.filtro,
              estado: p.estado,
              creado: p.creado,
              parametros: p.parametros,
              original: p.original,
              originalClave: p.originalClave,
              resultado: p.resultado,
              resultadoClave: p.resultadoClave,
              error: p.error,
              publicacionId: p.publicacionId,
              metricas: m,
            )
          else
            p,
      ],
    );
  }

  @override
  Future<Procesamiento> procesamiento(String id) async {
    await espera?.future;
    if (fallo != null) throw fallo!;
    return historialLista.firstWhere(
      (p) => p.id == id,
      orElse: () => throw const FalloApi(estado: 404, codigo: 'no_encontrado'),
    );
  }

  @override
  Future<Procesamiento> reintentar(Procesamiento procesamiento) async {
    reintentados.add(procesamiento.id);
    final nuevo = await aplicar(
      ruta: 'original.webp',
      filtro: procesamiento.filtro,
    );
    // El filtro repetido es de la misma foto.
    historialLista[historialLista.indexWhere((p) => p.id == nuevo.id)] = nuevo
        .conOriginal(
          original: procesamiento.original,
          clave: procesamiento.originalClave,
        );
    return historialLista.firstWhere((p) => p.id == nuevo.id);
  }

  @override
  Future<void> guardarResultado(Procesamiento procesamiento) async {
    guardados.add(procesamiento.id);
    await espera?.future;
    if (falloGuardado != null) throw falloGuardado!;
  }
}

class _Aviso extends ChangeNotifier {
  void avisar() => notifyListeners();
}

const autorPropio = Autor(id: 'yo-id', usuario: 'ana_p');
const autorAjeno = Autor(id: 'otro-id', usuario: 'beto_r');

/// Una publicación con las direcciones que entrega el backend.
Publicacion publicacionDe(
  String id, {
  Autor autor = autorAjeno,
  String texto = '',
  int meGusta = 0,
  bool meGustaMio = false,
  int comentarios = 0,
  bool privada = false,
  DateTime? creada,
}) => Publicacion(
  id: id,
  autor: autor,
  imagen: 'http://servidor/r/$id.jpg?firma=1',
  imagenClave: 'resultados/${autor.id}/$id.jpg',
  filtro: Filtro.ups,
  creada: creada ?? DateTime(2026, 11, 28, 10),
  texto: texto,
  meGusta: meGusta,
  meGustaMio: meGustaMio,
  comentarios: comentarios,
  privada: privada,
);

/// Publicaciones y me gusta en memoria para las pruebas de páginas y
/// controladores. El cursor de cada página es el índice del primer elemento
/// que sigue.
class PublicacionesFalsas implements PublicacionesRepositorio {
  PublicacionesFalsas({List<Publicacion>? publicaciones})
    : lista = publicaciones ?? [];

  /// Todas las publicaciones, de la más nueva a la más antigua.
  final List<Publicacion> lista;

  /// Si no es nulo, las lecturas fallan con él.
  FalloApi? fallo;

  /// Si no es nulo, publicar, editar y eliminar fallan con él.
  FalloApi? falloEscritura;

  /// Si no es nulo, dar o quitar un me gusta falla con él.
  Object? falloMeGusta;

  /// Si no es nulo, el me gusta espera a que se complete.
  Completer<void>? esperaMeGusta;

  /// Si no es nulo, cada página de Inicio espera a que se complete.
  Completer<void>? esperaInicio;

  final paginasInicio = <String?>[];
  final paginasUsuario = <String>[];
  final publicadas = <({String procesamientoId, String texto, bool privada})>[];
  final llamadasMeGusta = <({String id, bool dar})>[];
  final actualizadas = <({String id, String? texto, bool? privada})>[];
  final eliminadas = <String>[];
  final _cambios = _Aviso();
  final _contadores = StreamController<CambioPublicacion>.broadcast();
  final _reconectado = StreamController<void>.broadcast();
  final _nuevas = StreamController<PublicacionNuevaRemota>.broadcast();

  @override
  Listenable get cambios => _cambios;

  @override
  Stream<CambioPublicacion> get contadores => _contadores.stream;

  @override
  Stream<PublicacionNuevaRemota> get nuevas => _nuevas.stream;

  /// Simula una publicación nueva de [autorId] que llega en tiempo real.
  void emitirNueva(String id, {String autorId = 'otro-id'}) =>
      _nuevas.add(PublicacionNuevaRemota(id, autorId));

  @override
  Stream<void> get reconectado => _reconectado.stream;

  /// Simula un cambio de contadores que llega en tiempo real.
  void emitir(CambioPublicacion cambio) => _contadores.add(cambio);

  /// Simula que la conexión de tiempo real se restableció tras un corte.
  void reconectar() => _reconectado.add(null);

  @override
  Future<Publicacion> publicar({
    required String procesamientoId,
    required String texto,
    bool privada = false,
  }) async {
    publicadas.add((
      procesamientoId: procesamientoId,
      texto: texto,
      privada: privada,
    ));
    if (falloEscritura != null) throw falloEscritura!;
    final nueva = publicacionDe(
      'pub-${publicadas.length}',
      autor: autorPropio,
      texto: texto.trim(),
      privada: privada,
    );
    lista.insert(0, nueva);
    _cambios.avisar();
    return nueva;
  }

  @override
  Future<Pagina<Publicacion>> inicio({String? cursor, int? limite}) async {
    paginasInicio.add(cursor);
    await esperaInicio?.future;
    if (fallo != null) throw fallo!;
    return _pagina(
      [
        for (final p in lista)
          if (!p.privada) p,
      ],
      cursor,
      limite ?? 10,
    );
  }

  @override
  Future<Pagina<Publicacion>> deUsuario(
    String usuarioId, {
    String? cursor,
    int? limite,
  }) async {
    paginasUsuario.add('$usuarioId:${cursor ?? ''}');
    if (fallo != null) throw fallo!;
    final propias = usuarioId == autorPropio.id;
    return _pagina(
      [
        for (final p in lista)
          if (p.autor.id == usuarioId && (propias || !p.privada)) p,
      ],
      cursor,
      limite ?? 18,
    );
  }

  @override
  Future<Publicacion> publicacion(String id) async {
    if (fallo != null) throw fallo!;
    return lista.firstWhere(
      (p) => p.id == id,
      orElse: () => throw const FalloApi(estado: 404, codigo: 'no_encontrado'),
    );
  }

  @override
  Future<EstadoMeGusta> meGusta(String id, {required bool darMeGusta}) async {
    llamadasMeGusta.add((id: id, dar: darMeGusta));
    await esperaMeGusta?.future;
    if (falloMeGusta != null) throw falloMeGusta!;
    final i = lista.indexWhere((p) => p.id == id);
    if (i < 0) throw const FalloApi(estado: 404, codigo: 'no_encontrado');
    final actual = lista[i];
    // Idempotente, como el servidor: solo cuenta si cambia el estado.
    final total =
        actual.meGusta +
        (actual.meGustaMio == darMeGusta ? 0 : (darMeGusta ? 1 : -1));
    lista[i] = actual.copyWith(meGusta: total, meGustaMio: darMeGusta);
    final estado = EstadoMeGusta(
      publicacionId: id,
      meGusta: total,
      meGustaMio: darMeGusta,
    );
    _contadores.add(CambioPublicacion.deEstado(estado));
    return estado;
  }

  @override
  Future<Publicacion> actualizar(
    String id, {
    String? texto,
    bool? privada,
  }) async {
    actualizadas.add((id: id, texto: texto, privada: privada));
    if (falloEscritura != null) throw falloEscritura!;
    final i = lista.indexWhere((p) => p.id == id);
    if (i < 0) throw const FalloApi(estado: 404, codigo: 'no_encontrado');
    lista[i] = lista[i].copyWith(texto: texto, privada: privada);
    _cambios.avisar();
    return lista[i];
  }

  @override
  Future<void> eliminar(String id) async {
    eliminadas.add(id);
    if (falloEscritura != null) throw falloEscritura!;
    lista.removeWhere((p) => p.id == id);
    _cambios.avisar();
  }

  Pagina<Publicacion> _pagina(
    List<Publicacion> todas,
    String? cursor,
    int limite,
  ) {
    final desde = cursor == null ? 0 : int.parse(cursor);
    final hasta = (desde + limite).clamp(0, todas.length);
    return Pagina(
      elementos: todas.sublist(desde, hasta),
      siguienteCursor: hasta < todas.length ? '$hasta' : null,
      hayMas: hasta < todas.length,
    );
  }
}

/// Un comentario de [autorAjeno] en la publicación [publicacionId].
Comentario comentarioDe(
  String id, {
  String publicacionId = 'p1',
  Autor autor = autorAjeno,
  String texto = 'Muy buena foto',
}) => Comentario(
  id: id,
  publicacionId: publicacionId,
  autor: autor,
  texto: texto,
  creado: DateTime(2026, 11, 28, 11),
);

/// Comentarios en memoria para las pruebas de páginas y controladores, del
/// más antiguo al más nuevo.
class ComentariosFalsos implements ComentariosRepositorio {
  ComentariosFalsos({List<Comentario>? comentarios})
    : lista = comentarios ?? [];

  final List<Comentario> lista;

  /// Si no es nulo, las lecturas fallan con él.
  FalloApi? fallo;

  /// Si no es nulo, comentar y eliminar fallan con él.
  FalloApi? falloEscritura;
  Completer<void>? espera;
  final paginas = <String?>[];
  final enviados = <String>[];
  final eliminados = <String>[];
  int _siguiente = 0;
  final _eventos = StreamController<EventoComentario>.broadcast();
  final _reconectado = StreamController<void>.broadcast();

  @override
  Stream<EventoComentario> get eventos => _eventos.stream;

  @override
  Stream<void> get reconectado => _reconectado.stream;

  /// Simula un comentario nuevo o eliminado que llega en tiempo real.
  void emitir(EventoComentario evento) => _eventos.add(evento);

  /// Simula que la conexión de tiempo real se restableció tras un corte.
  void reconectar() => _reconectado.add(null);

  @override
  Future<Pagina<Comentario>> dePublicacion(
    String publicacionId, {
    String? cursor,
    int? limite,
  }) async {
    paginas.add(cursor);
    if (fallo != null) throw fallo!;
    final todos = [
      for (final c in lista)
        if (c.publicacionId == publicacionId) c,
    ];
    final desde = cursor == null ? 0 : int.parse(cursor);
    final hasta = (desde + (limite ?? 20)).clamp(0, todos.length);
    return Pagina(
      elementos: todos.sublist(desde, hasta),
      siguienteCursor: hasta < todos.length ? '$hasta' : null,
      hayMas: hasta < todos.length,
    );
  }

  @override
  Future<Comentario> comentar(String publicacionId, String texto) async {
    enviados.add(texto);
    await espera?.future;
    if (falloEscritura != null) throw falloEscritura!;
    final nuevo = comentarioDe(
      'nuevo-${++_siguiente}',
      publicacionId: publicacionId,
      autor: autorPropio,
      texto: texto.trim(),
    );
    lista.add(nuevo);
    return nuevo;
  }

  @override
  Future<void> eliminar(String comentarioId) async {
    eliminados.add(comentarioId);
    if (falloEscritura != null) throw falloEscritura!;
    lista.removeWhere((c) => c.id == comentarioId);
  }
}

/// La ficha técnica de un filtro con [kernels] kernels (dos por omisión)
/// sobre una foto de 1170 × 576.
MetricasGpu metricasDeEjemplo({int kernels = 2}) => MetricasGpu(
  gpuSolicitudId: 'e0e028d9c1b24a7f9f3a5d6e7b8c9d0a',
  ancho: 1170,
  alto: 576,
  hilosLanzados: 681984 * kernels,
  msKernel: 0.95,
  msCpuGpu: 0.98,
  msGpuCpu: 2.99,
  msTotalServicio: 57.23,
  msTotalApi: 2451.88,
  tiemposServicio: const TiemposServicio(
    decodificacion: 39.85,
    cola: 0.14,
    gpu: 12.99,
    codificacion: 4,
    total: 57.23,
  ),
  kernels: [
    for (var i = 0; i < kernels; i++)
      KernelGpu(
        orden: i + 1,
        kernel: const [
          'convolucion_gris',
          'sobel',
          'colorear_ups',
          'mezcla_final',
        ][i % 4],
        bloque: (16, 16),
        grid: (74, 36),
        hilos: 681984,
        ms: i == 0 ? 0.30 : 0.65 / (kernels - 1),
      ),
  ],
);

/// La ficha de un filtro que falló antes de lanzar kernels: sin cifras.
MetricasGpu metricasSinCifras() => const MetricasGpu();
