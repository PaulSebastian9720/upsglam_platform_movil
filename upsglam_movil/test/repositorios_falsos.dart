import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/modelos/perfil.dart';
import 'package:upsglam_movil/modelos/procesamiento.dart';
import 'package:upsglam_movil/repositorios/procesamiento_repositorio.dart';
import 'package:upsglam_movil/repositorios/perfil_repositorio.dart';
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

  @override
  Future<Perfil> miPerfil() async {
    await espera?.future;
    if (fallo != null) throw fallo!;
    return propio;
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
}) => Procesamiento(
  id: id,
  filtro: filtro,
  estado: EstadoProcesamiento.lista,
  creado: creado ?? DateTime(2026, 11, 28, 10),
  original: 'http://servidor/o/$id.webp?firma=1',
  originalClave: 'originales/yo-id/$id.webp',
  resultado: 'http://servidor/r/$id.jpg?firma=1',
  resultadoClave: 'resultados/yo-id/$id.jpg',
);

/// Un procesamiento que el servidor no pudo terminar.
Procesamiento procesamientoFallo(String id, {Filtro filtro = Filtro.media}) =>
    Procesamiento(
      id: id,
      filtro: filtro,
      estado: EstadoProcesamiento.fallo,
      creado: DateTime(2026, 11, 28, 9),
      original: 'http://servidor/o/$id.webp?firma=1',
      originalClave: 'originales/yo-id/$id.webp',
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
  final aplicados = <({String ruta, Filtro filtro})>[];
  final guardados = <String>[];
  final reintentados = <String>[];
  final paginas = <String?>[];
  int _siguiente = 0;
  final _cambios = _Aviso();

  @override
  Listenable get cambios => _cambios;

  @override
  Future<Procesamiento> aplicar({
    required String ruta,
    required Filtro filtro,
  }) async {
    aplicados.add((ruta: ruta, filtro: filtro));
    try {
      await espera?.future;
      if (errorInesperado != null) throw errorInesperado!;
      if (fallo != null && (fallosPendientes ?? 1) > 0) {
        if (fallosPendientes != null) fallosPendientes = fallosPendientes! - 1;
        throw fallo!;
      }
      final nuevo = procesamientoLista('n${++_siguiente}', filtro: filtro);
      historialLista.insert(0, nuevo);
      return nuevo;
    } finally {
      _cambios.avisar();
    }
  }

  @override
  Future<Pagina<Procesamiento>> historial({String? cursor, int? limite}) async {
    paginas.add(cursor);
    await espera?.future;
    if (fallo != null) throw fallo!;
    final tamano = limite ?? 15;
    final desde = cursor == null ? 0 : int.parse(cursor);
    final hasta = (desde + tamano).clamp(0, historialLista.length);
    return Pagina(
      elementos: historialLista.sublist(desde, hasta),
      siguienteCursor: hasta < historialLista.length ? '$hasta' : null,
      hayMas: hasta < historialLista.length,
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
    return aplicar(ruta: 'original.webp', filtro: procesamiento.filtro);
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
