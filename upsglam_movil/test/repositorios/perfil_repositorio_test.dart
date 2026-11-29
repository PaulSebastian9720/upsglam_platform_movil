import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/repositorios/perfil_repositorio.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';

import '../servicios/sesion_service_falso.dart';

const _perfil = {
  'id': 'yo-id',
  'usuario': 'ana_p',
  'nombre': 'Ana Paz',
  'correo': 'ana@correo.com',
  'descripcion': 'Fotografía y filtros',
  'avatarUrl': 'http://servidor/avatares/yo-id/1.webp',
  'publicaciones': 7,
  'meGusta': 31,
  'seguidores': 4,
  'loSigo': false,
};

http.Response _json(int estado, Object cuerpo) => http.Response(
  jsonEncode(cuerpo),
  estado,
  headers: {'content-type': 'application/json'},
);

void main() {
  late SesionServiceFalso sesion;
  late List<http.Request> pedidas;
  late http.Response Function(http.Request) responder;

  PerfilRepositorio repositorio({
    Listenable? cambiosPublicaciones,
    Listenable? cambiosSeguimiento,
  }) => PerfilRepositorio(
    ApiService(
      sesion,
      urlBase: 'http://servidor/api',
      cliente: MockClient((peticion) async {
        pedidas.add(peticion);
        return responder(peticion);
      }),
    ),
    sesion,
    cambiosPublicaciones: cambiosPublicaciones,
    cambiosSeguimiento: cambiosSeguimiento,
  );

  Future<FalloApi> falla(Future<Object?> Function() llamada) async {
    try {
      await llamada();
    } on FalloApi catch (e) {
      return e;
    }
    fail('Debía lanzar FalloApi');
  }

  setUp(() {
    sesion = SesionServiceFalso()..usuario = 'yo-id';
    pedidas = [];
    responder = (_) => _json(200, _perfil);
  });

  test('mi identificador sale de la sesión', () {
    expect(repositorio().miId, 'yo-id');
    sesion.tokenActual = null;
    expect(repositorio().miId, '');
  });

  group('miPerfil', () {
    test('pide GET /yo y lee el esquema perfil', () async {
      final perfil = await repositorio().miPerfil();
      expect(pedidas.single.method, 'GET');
      expect(pedidas.single.url.path, '/api/yo');
      expect(perfil.id, 'yo-id');
      expect(perfil.usuario, 'ana_p');
      expect(perfil.nombre, 'Ana Paz');
      expect(perfil.correo, 'ana@correo.com');
      expect(perfil.descripcion, 'Fotografía y filtros');
      expect(perfil.avatar, 'http://servidor/avatares/yo-id/1.webp');
      expect(perfil.publicaciones, 7);
      expect(perfil.meGusta, 31);
      expect(perfil.seguidores, 4);
      expect(perfil.loSigo, isFalse);
    });

    test('sin avatar el avatarUrl nulo deja el avatar vacío', () async {
      responder = (_) => _json(200, {..._perfil, 'avatarUrl': null});
      expect((await repositorio().miPerfil()).avatar, isNull);
    });

    test('una respuesta sin id o usuario es un error de formato', () {
      responder = (_) => _json(200, {'nombre': 'Ana'});
      expect(repositorio().miPerfil(), throwsFormatException);
      responder = (_) => _json(200, ['no', 'es', 'un', 'perfil']);
      expect(repositorio().miPerfil(), throwsFormatException);
    });

    test('el error del backend llega como FalloApi', () async {
      responder = (_) => _json(404, {'codigo': 'no_encontrado'});
      final e = await falla(repositorio().miPerfil);
      expect(e.estado, 404);
      expect(e.codigo, 'no_encontrado');
    });

    test('sin red llega como sinConexion', () async {
      final repo = PerfilRepositorio(
        ApiService(
          sesion,
          urlBase: 'http://servidor/api',
          cliente: MockClient((_) async => throw http.ClientException('x')),
        ),
        sesion,
      );
      expect((await falla(repo.miPerfil)).sinConexion, isTrue);
    });
  });

  group('perfil', () {
    test('el de otra persona se pide a /usuarios/{id}', () async {
      responder = (_) => _json(200, {
        ..._perfil,
        'id': 'otra-id',
        'usuario': 'dani',
        'correo': null,
        'loSigo': true,
      });
      final perfil = await repositorio().perfil('otra-id');
      expect(pedidas.single.url.path, '/api/usuarios/otra-id');
      expect(perfil.usuario, 'dani');
      expect(perfil.correo, isNull);
      expect(perfil.loSigo, isTrue);
    });

    test('el propio se pide a /yo para recibir el correo', () async {
      final perfil = await repositorio().perfil('yo-id');
      expect(pedidas.single.url.path, '/api/yo');
      expect(perfil.correo, 'ana@correo.com');
    });

    test('el id se codifica en la ruta', () async {
      responder = (_) => _json(404, {'codigo': 'no_encontrado'});
      await falla(() => repositorio().perfil('a/b?c'));
      expect(pedidas.single.url.toString(), contains('/usuarios/a%2Fb%3Fc'));
    });

    test('un perfil inexistente es un 404', () async {
      responder = (_) => _json(404, {'codigo': 'no_encontrado'});
      expect((await falla(() => repositorio().perfil('x'))).estado, 404);
    });
  });

  group('actualizar', () {
    test('envía PATCH /yo con nombre y descripción', () async {
      responder = (_) => _json(200, {..._perfil, 'nombre': 'Ana María'});
      final perfil = await repositorio().actualizar(
        nombre: 'Ana María',
        descripcion: 'Hola',
      );
      final p = pedidas.single;
      expect(p.method, 'PATCH');
      expect(p.url.path, '/api/yo');
      expect(jsonDecode(p.body), {
        'nombre': 'Ana María',
        'descripcion': 'Hola',
      });
      expect(perfil.nombre, 'Ana María');
    });

    test('un dato inválido llega con su campo', () async {
      responder = (_) =>
          _json(422, {'codigo': 'campo_invalido', 'campo': 'descripcion'});
      final e = await falla(
        () => repositorio().actualizar(nombre: 'Ana', descripcion: 'x'),
      );
      expect(e.estado, 422);
      expect(e.campo, 'descripcion');
    });
  });

  group('cambiarAvatar', () {
    late Directory carpeta;
    late File archivo;

    setUp(() {
      carpeta = Directory.systemTemp.createTempSync('avatar_prueba');
      archivo = File('${carpeta.path}/foto_lista.webp')
        ..writeAsBytesSync(utf8.encode('RIFFxxxxWEBPcontenido'));
    });
    tearDown(() => carpeta.deleteSync(recursive: true));

    test('sube la parte imagen con PUT /yo/avatar', () async {
      responder = (_) =>
          _json(200, {..._perfil, 'avatarUrl': 'http://x/n.webp'});
      final perfil = await repositorio().cambiarAvatar(
        Foto(ruta: archivo.path),
      );
      final p = pedidas.single;
      expect(p.method, 'PUT');
      expect(p.url.path, '/api/yo/avatar');
      expect(p.headers['content-type'], startsWith('multipart/form-data'));
      expect(p.headers['Authorization'], 'Bearer token-1');
      expect(p.body, contains('name="imagen"'));
      expect(p.body, contains('filename="foto_lista.webp"'));
      expect(p.body, contains('contenido'));
      expect(perfil.avatar, 'http://x/n.webp');
    });

    test('ante un 401 renueva y vuelve a subir el archivo completo', () async {
      var llamadas = 0;
      responder = (_) => ++llamadas == 1
          ? _json(401, {'codigo': 'no_autenticado'})
          : _json(200, _perfil);
      await repositorio().cambiarAvatar(Foto(ruta: archivo.path));
      expect(pedidas, hasLength(2));
      expect(pedidas.last.headers['Authorization'], 'Bearer token-2');
      expect(pedidas.last.body, contains('contenido'));
    });

    test('413 y 415 llegan como alertas de la regla 05', () async {
      responder = (_) => _json(413, {'codigo': 'archivo_muy_grande'});
      expect(
        (await falla(
          () => repositorio().cambiarAvatar(Foto(ruta: archivo.path)),
        )).fotoMuyGrande,
        isTrue,
      );
      responder = (_) => _json(415, {'codigo': 'formato_no_admitido'});
      expect(
        (await falla(
          () => repositorio().cambiarAvatar(Foto(ruta: archivo.path)),
        )).archivoNoValido,
        isTrue,
      );
    });

    test('502 de Storage llega como error sin alerta', () async {
      responder = (_) => _json(502, {'codigo': 'storage_no_disponible'});
      final e = await falla(
        () => repositorio().cambiarAvatar(Foto(ruta: archivo.path)),
      );
      expect(e.estado, 502);
      expect(e.alerta, isNull);
    });
  });

  group('perfil propio recordado durante la sesión', () {
    Future<void> turno() => Future<void>.delayed(Duration.zero);

    test('al principio no hay nada recordado', () {
      expect(repositorio().perfilGuardado.value, isNull);
    });

    test(
      'abrirlo por segunda vez lo muestra al instante y lo refresca',
      () async {
        final espera = Completer<void>();
        var llamadas = 0;
        final repo = PerfilRepositorio(
          ApiService(
            sesion,
            urlBase: 'http://servidor/api',
            cliente: MockClient((_) async {
              if (++llamadas == 1) return _json(200, _perfil);
              await espera.future;
              return _json(200, {..._perfil, 'publicaciones': 8});
            }),
          ),
          sesion,
        );
        await repo.miPerfil();

        final cambios = <int>[];
        repo.perfilGuardado.addListener(
          () => cambios.add(repo.perfilGuardado.value!.publicaciones),
        );
        final refresco = repo.miPerfil();
        // Con la red todavía en camino, ya hay algo que mostrar.
        expect(repo.perfilGuardado.value!.publicaciones, 7);
        expect(repo.perfilGuardado.value!.nombre, 'Ana Paz');
        expect(cambios, isEmpty);

        espera.complete();
        expect((await refresco).publicaciones, 8);
        expect(repo.perfilGuardado.value!.publicaciones, 8);
        expect(cambios, [8]);
      },
    );

    test('si el refresco falla se conserva lo recordado', () async {
      final repo = repositorio();
      await repo.miPerfil();
      responder = (_) => _json(500, {'codigo': 'error_interno'});
      await falla(repo.miPerfil);
      expect(repo.perfilGuardado.value!.nombre, 'Ana Paz');
    });

    test('editar el nombre o la descripción actualiza lo recordado', () async {
      final repo = repositorio();
      await repo.miPerfil();
      responder = (_) => _json(200, {..._perfil, 'nombre': 'Ana María'});
      await repo.actualizar(nombre: 'Ana María', descripcion: 'Hola');
      expect(repo.perfilGuardado.value!.nombre, 'Ana María');
    });

    test('cambiar el avatar actualiza lo recordado', () async {
      final carpeta = Directory.systemTemp.createTempSync('avatar_guardado');
      addTearDown(() => carpeta.deleteSync(recursive: true));
      final archivo = File('${carpeta.path}/f.webp')
        ..writeAsBytesSync(utf8.encode('RIFFxxxxWEBPcontenido'));
      final repo = repositorio();
      await repo.miPerfil();
      responder = (_) =>
          _json(200, {..._perfil, 'avatarUrl': 'http://x/nuevo.webp'});
      await repo.cambiarAvatar(Foto(ruta: archivo.path));
      expect(repo.perfilGuardado.value!.avatar, 'http://x/nuevo.webp');
    });

    test(
      'publicar o eliminar vuelve a pedir el perfil y lo actualiza',
      () async {
        final publicaciones = _Aviso();
        final repo = repositorio(cambiosPublicaciones: publicaciones);
        await repo.miPerfil();

        responder = (_) => _json(200, {..._perfil, 'publicaciones': 8});
        publicaciones.avisar(); // publicar
        await turno();
        await turno();
        expect(repo.perfilGuardado.value!.publicaciones, 8);

        responder = (_) => _json(200, {..._perfil, 'publicaciones': 7});
        publicaciones.avisar(); // eliminar
        await turno();
        await turno();
        expect(repo.perfilGuardado.value!.publicaciones, 7);
      },
    );

    test('seguir o dejar de seguir vuelve a pedir el perfil', () async {
      final seguimiento = _Aviso();
      final repo = repositorio(cambiosSeguimiento: seguimiento);
      await repo.miPerfil();
      responder = (_) => _json(200, {..._perfil, 'seguidores': 5});
      seguimiento.avisar();
      await turno();
      await turno();
      expect(repo.perfilGuardado.value!.seguidores, 5);
    });

    test('sin nada recordado, un aviso no pide nada', () async {
      final publicaciones = _Aviso();
      final repo = repositorio(cambiosPublicaciones: publicaciones);
      publicaciones.avisar();
      await turno();
      expect(pedidas, isEmpty);
      expect(repo.perfilGuardado.value, isNull);
    });

    test('el perfil de otra persona no se recuerda como el propio', () async {
      final repo = repositorio();
      responder = (_) => _json(200, {..._perfil, 'id': 'otra-id'});
      await repo.perfil('otra-id');
      expect(repo.perfilGuardado.value, isNull);
    });

    test('cerrar la sesión borra lo recordado', () async {
      final repo = repositorio();
      await repo.miPerfil();
      expect(repo.perfilGuardado.value, isNotNull);
      sesion.emitir(haySesion: false);
      await turno();
      expect(repo.perfilGuardado.value, isNull);
    });

    test('otra cuenta no ve datos de la anterior', () async {
      final repo = repositorio();
      await repo.miPerfil();
      sesion.emitir(haySesion: false);
      await turno();

      sesion
        ..usuario = 'otra-id'
        ..emitir(haySesion: true);
      expect(repo.perfilGuardado.value, isNull);

      responder = (_) => _json(200, {
        ..._perfil,
        'id': 'otra-id',
        'usuario': 'dani',
        'nombre': 'Daniel',
      });
      await repo.miPerfil();
      expect(repo.perfilGuardado.value!.nombre, 'Daniel');
    });

    test(
      'una respuesta que llega tras cerrar la sesión no se recuerda',
      () async {
        final espera = Completer<void>();
        final repo = PerfilRepositorio(
          ApiService(
            sesion,
            urlBase: 'http://servidor/api',
            cliente: MockClient((_) async {
              await espera.future;
              return _json(200, _perfil);
            }),
          ),
          sesion,
        );
        final pedido = repo.miPerfil();
        await turno();
        sesion.emitir(haySesion: false);
        await turno();
        espera.complete();
        await pedido;
        expect(repo.perfilGuardado.value, isNull);
      },
    );

    test('una respuesta antigua no pisa una más nueva', () async {
      final primera = Completer<void>();
      var llamadas = 0;
      final repo = PerfilRepositorio(
        ApiService(
          sesion,
          urlBase: 'http://servidor/api',
          cliente: MockClient((_) async {
            if (++llamadas == 1) {
              await primera.future;
              return _json(200, {..._perfil, 'nombre': 'Antiguo'});
            }
            return _json(200, {..._perfil, 'nombre': 'Nuevo'});
          }),
        ),
        sesion,
      );
      final lenta = repo.miPerfil();
      await turno();
      await repo.miPerfil();
      primera.complete();
      await lenta;
      expect(repo.perfilGuardado.value!.nombre, 'Nuevo');
    });
  });
}

class _Aviso extends ChangeNotifier {
  void avisar() => notifyListeners();
}
