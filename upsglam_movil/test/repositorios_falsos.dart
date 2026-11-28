import 'dart:async';

import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/pagina.dart';
import 'package:upsglam_movil/modelos/perfil.dart';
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
