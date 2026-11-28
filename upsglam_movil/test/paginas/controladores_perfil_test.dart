import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/modelos/archivo_no_valido.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/perfil.dart';
import 'package:upsglam_movil/paginas/editar_perfil/editar_perfil_controller.dart';
import 'package:upsglam_movil/paginas/seguidores/seguidores_controller.dart';
import 'package:upsglam_movil/componentes/app_alerta.dart';

import '../fotos_falsas.dart';
import '../repositorios_falsos.dart';

Perfil _persona(String id, {bool loSigo = false, int seguidores = 2}) =>
    Perfil(id: id, usuario: 'u_$id', seguidores: seguidores, loSigo: loSigo);

void main() {
  group('SeguidoresController', () {
    late PerfilesFalsos perfiles;
    late SeguidosFalsos seguidos;
    late SeguidoresController control;

    setUp(() {
      perfiles = PerfilesFalsos(otros: {'a': _persona('a', loSigo: true)});
      seguidos = SeguidosFalsos(seguidores: [_persona('a'), _persona('b')]);
      control = SeguidoresController(seguidos, perfiles);
    });

    test('pide la página al repositorio con el cursor', () async {
      final pagina = await control.pagina(null);
      expect(pagina.elementos.map((p) => p.id), ['a', 'b']);
      await control.pagina('1');
      expect(seguidos.llamadas, ['seguidores:null', 'seguidores:1']);
    });

    test('seguir cambia al instante y confirma con el servidor', () async {
      final espera = seguidos.espera = Completer<void>();
      final a = _persona('a');
      final futuro = control.alternar(a);
      expect(control.visible(a).loSigo, isTrue);
      expect(control.visible(a).seguidores, 3);
      espera.complete();
      await futuro;
      expect(control.visible(a).loSigo, isTrue);
      expect(seguidos.llamadas, ['seguir:a']);
    });

    test('dejar de seguir envía la baja', () async {
      final a = _persona('a', loSigo: true);
      await control.alternar(a);
      expect(control.visible(a).loSigo, isFalse);
      expect(seguidos.llamadas, ['dejar:a']);
    });

    test('si falla se deshace', () async {
      seguidos.fallo = const FalloApi(estado: 503);
      final a = _persona('a');
      await control.alternar(a);
      expect(control.visible(a).loSigo, isFalse);
      expect(control.visible(a).seguidores, 2);
    });

    test('un doble toque no envía dos veces', () async {
      final espera = seguidos.espera = Completer<void>();
      final a = _persona('a');
      final primero = control.alternar(a);
      await control.alternar(a);
      espera.complete();
      await primero;
      expect(seguidos.llamadas, ['seguir:a']);
    });

    test('actualizar trae a la persona de nuevo; si falla, conserva', () async {
      final a = _persona('a');
      await control.actualizar('a');
      expect(control.visible(a).loSigo, isTrue);
      perfiles.fallo = const FalloApi(estado: 503);
      await control.actualizar('a');
      expect(control.visible(a).loSigo, isTrue);
    });

    test('avisa a la página de cada cambio', () async {
      var avisos = 0;
      control.addListener(() => avisos++);
      await control.alternar(_persona('b'));
      expect(avisos, 2);
    });
  });

  group('EditarPerfilController', () {
    late PerfilesFalsos perfiles;
    late FotosFalsas fotos;

    EditarPerfilController crear() => EditarPerfilController(perfiles, fotos);

    Future<EditarPerfilController> cargado() async {
      final c = crear();
      await Future<void>.delayed(Duration.zero);
      return c;
    }

    setUp(() {
      perfiles = PerfilesFalsos();
      fotos = FotosFalsas();
    });

    test('carga mi perfil', () async {
      final c = await cargado();
      expect(c.perfil?.usuario, 'ana_p');
      expect(c.cargando, isFalse);
      expect(c.fallo, isFalse);
    });

    test('si no carga, queda en fallo y se puede reintentar', () async {
      perfiles.fallo = const FalloApi(alerta: TipoAlerta.sinConexion);
      final c = await cargado();
      expect(c.fallo, isTrue);
      perfiles.fallo = null;
      await c.cargar();
      expect(c.fallo, isFalse);
      expect(c.perfil, isNotNull);
    });

    group('guardar', () {
      test('quita los espacios de los bordes y guarda', () async {
        final c = await cargado();
        expect(
          await c.guardar(nombre: '  Ana María ', descripcion: ' Hola '),
          ResultadoGuardado.guardado,
        );
        expect(perfiles.cambios.single, {
          'nombre': 'Ana María',
          'descripcion': 'Hola',
        });
        expect(c.perfil?.nombre, 'Ana María');
      });

      test('un campo rechazado se indica por su campo', () async {
        final c = await cargado();
        perfiles.fallo = const FalloApi(estado: 422, campo: 'nombre');
        expect(
          await c.guardar(nombre: 'Ana', descripcion: ''),
          ResultadoGuardado.nombreRechazado,
        );
        perfiles.fallo = const FalloApi(estado: 422, campo: 'descripcion');
        expect(
          await c.guardar(nombre: 'Ana', descripcion: ''),
          ResultadoGuardado.descripcionRechazada,
        );
      });

      test('sin conexión y otros errores', () async {
        final c = await cargado();
        perfiles.fallo = const FalloApi(alerta: TipoAlerta.sinConexion);
        expect(
          await c.guardar(nombre: 'Ana', descripcion: ''),
          ResultadoGuardado.sinConexion,
        );
        perfiles.fallo = const FalloApi(estado: 500);
        expect(
          await c.guardar(nombre: 'Ana', descripcion: ''),
          ResultadoGuardado.fallo,
        );
        expect(c.guardando, isFalse);
      });

      test('un segundo toque mientras guarda no hace nada', () async {
        final c = await cargado();
        final espera = perfiles.espera = Completer<void>();
        final primero = c.guardar(nombre: 'Ana', descripcion: '');
        expect(c.guardando, isTrue);
        expect(await c.guardar(nombre: 'Ana', descripcion: ''), isNull);
        espera.complete();
        expect(await primero, ResultadoGuardado.guardado);
        expect(perfiles.cambios, hasLength(1));
      });
    });

    group('cambiarFoto', () {
      test('sube la foto elegida y descarta la copia', () async {
        final c = await cargado();
        fotos.alElegir = () => const Foto(ruta: 'a.webp');
        expect(await c.cambiarFoto(), ResultadoFoto.cambiada);
        expect(fotos.paraAvatares, [true]);
        expect(perfiles.avatares.single.ruta, 'a.webp');
        expect(c.perfil?.avatar, contains('avatares'));
        expect(fotos.descartadas, 1);
        expect(c.subiendoFoto, isFalse);
      });

      test('cancelar la galería no sube nada', () async {
        final c = await cargado();
        expect(await c.cambiarFoto(), ResultadoFoto.cancelada);
        expect(perfiles.avatares, isEmpty);
      });

      test('un archivo que no es foto da archivoNoValido', () async {
        final c = await cargado();
        fotos.alElegir = () => throw const ArchivoNoValido();
        expect(await c.cambiarFoto(), ResultadoFoto.archivoNoValido);
        expect(perfiles.avatares, isEmpty);
      });

      test('el 415 y el 413 del backend dan su resultado y limpian', () async {
        final c = await cargado();
        fotos.alElegir = () => const Foto(ruta: 'a.webp');
        perfiles.fallo = const FalloApi(
          estado: 415,
          alerta: TipoAlerta.archivoNoValido,
        );
        expect(await c.cambiarFoto(), ResultadoFoto.archivoNoValido);
        perfiles.fallo = const FalloApi(
          estado: 413,
          alerta: TipoAlerta.fotoMuyGrande,
        );
        expect(await c.cambiarFoto(), ResultadoFoto.fotoMuyGrande);
        expect(fotos.descartadas, 2);
      });

      test(
        'sin conexión conserva la foto y reintenta sin elegir otra',
        () async {
          final c = await cargado();
          var elegidas = 0;
          fotos.alElegir = () {
            elegidas++;
            return const Foto(ruta: 'a.webp');
          };
          perfiles.fallo = const FalloApi(alerta: TipoAlerta.sinConexion);
          expect(await c.cambiarFoto(), ResultadoFoto.sinConexion);
          expect(fotos.descartadas, 0);
          perfiles.fallo = null;
          expect(await c.cambiarFoto(reintentar: true), ResultadoFoto.cambiada);
          expect(elegidas, 1);
          expect(perfiles.avatares, hasLength(2));
          expect(fotos.descartadas, 1);
        },
      );

      test('descartar la pendiente borra la copia', () async {
        final c = await cargado();
        fotos.alElegir = () => const Foto(ruta: 'a.webp');
        perfiles.fallo = const FalloApi(alerta: TipoAlerta.sinConexion);
        await c.cambiarFoto();
        await c.descartarPendiente();
        expect(fotos.descartadas, 1);
      });

      test('otro error del backend es un fallo', () async {
        final c = await cargado();
        fotos.alElegir = () => const Foto(ruta: 'a.webp');
        perfiles.fallo = const FalloApi(estado: 502);
        expect(await c.cambiarFoto(), ResultadoFoto.fallo);
      });

      test('mientras sube no se acepta otra elección ni se guarda', () async {
        final c = await cargado();
        fotos.alElegir = () => const Foto(ruta: 'a.webp');
        final espera = perfiles.espera = Completer<void>();
        final subida = c.cambiarFoto();
        await Future<void>.delayed(Duration.zero);
        expect(c.subiendoFoto, isTrue);
        expect(await c.cambiarFoto(), isNull);
        expect(await c.guardar(nombre: 'Ana', descripcion: ''), isNull);
        espera.complete();
        expect(await subida, ResultadoFoto.cambiada);
      });
    });
  });
}
