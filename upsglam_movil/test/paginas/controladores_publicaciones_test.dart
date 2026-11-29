import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/perfil.dart';
import 'package:upsglam_movil/modelos/resultado_publicar.dart';
import 'package:upsglam_movil/paginas/comentarios/comentarios_controller.dart';
import 'package:upsglam_movil/paginas/editar/editar_controller.dart';
import 'package:upsglam_movil/paginas/editar_publicacion/editar_publicacion_controller.dart';
import 'package:upsglam_movil/paginas/inicio/inicio_controller.dart';
import 'package:upsglam_movil/paginas/mis_publicaciones/mis_publicaciones_controller.dart';
import 'package:upsglam_movil/paginas/otro_perfil/otro_perfil_controller.dart';
import 'package:upsglam_movil/paginas/perfil/perfil_controller.dart';
import 'package:upsglam_movil/paginas/publicacion/publicacion_controller.dart';
import 'package:upsglam_movil/paginas/publicar/publicar_controller.dart';

import '../repositorios_falsos.dart';

void main() {
  late PublicacionesFalsas publicaciones;
  late PerfilesFalsos perfiles;
  late SeguidosFalsos seguidos;

  setUp(() {
    publicaciones = PublicacionesFalsas(
      publicaciones: [
        publicacionDe('a', meGusta: 5),
        publicacionDe('b', meGusta: 2, meGustaMio: true),
        publicacionDe('c', autor: autorPropio),
        publicacionDe('d', autor: autorPropio, privada: true),
      ],
    );
    perfiles = PerfilesFalsos();
    seguidos = SeguidosFalsos();
  });

  group('InicioController', () {
    late InicioController inicio;

    setUp(() => inicio = InicioController(publicaciones, perfiles, seguidos));
    tearDown(() => inicio.dispose());

    test('pide cada página con su cursor, sin interpretarlo', () async {
      publicaciones.lista.addAll([
        for (var i = 0; i < 12; i++) publicacionDe('x$i'),
      ]);
      final primera = await inicio.pagina(null);
      expect(primera.elementos, hasLength(10));
      expect(primera.hayMas, isTrue);
      final segunda = await inicio.pagina(primera.siguienteCursor);
      expect(segunda.elementos, hasLength(5));
      expect(publicaciones.paginasInicio, [null, '10']);
    });

    test('no trae las privadas, tampoco las mías', () async {
      final pagina = await inicio.pagina(null);
      expect(pagina.elementos.map((p) => p.id), ['a', 'b', 'c']);
    });

    test('un error de la API llega a quien pide la página', () async {
      publicaciones.fallo = const FalloApi(estado: 500);
      await expectLater(inicio.pagina(null), throwsA(isA<FalloApi>()));
    });

    test('el me gusta se ve al instante y se confirma con el total del '
        'servidor', () async {
      final espera = publicaciones.esperaMeGusta = Completer<void>();
      final a = publicacionDe('a', meGusta: 5);
      final futuro = inicio.alternarMeGusta(a);
      expect(inicio.visible(a).meGustaMio, isTrue);
      expect(inicio.visible(a).meGusta, 6);
      // Otra persona dio me gusta mientras tanto.
      publicaciones.lista[0] = publicaciones.lista[0].copyWith(meGusta: 7);
      espera.complete();
      await futuro;
      expect(inicio.visible(a).meGustaMio, isTrue);
      expect(inicio.visible(a).meGusta, 8);
      expect(publicaciones.llamadasMeGusta, [(id: 'a', dar: true)]);
    });

    test('quitar el me gusta envía la baja', () async {
      final b = publicacionDe('b', meGusta: 2, meGustaMio: true);
      await inicio.alternarMeGusta(b);
      expect(inicio.visible(b).meGustaMio, isFalse);
      expect(inicio.visible(b).meGusta, 1);
      expect(publicaciones.llamadasMeGusta, [(id: 'b', dar: false)]);
    });

    test(
      'si el servidor responde con error, el me gusta se revierte',
      () async {
        publicaciones.falloMeGusta = const FalloApi(estado: 503);
        final espera = publicaciones.esperaMeGusta = Completer<void>();
        final a = publicacionDe('a', meGusta: 5);
        final futuro = inicio.alternarMeGusta(a);
        expect(inicio.visible(a).meGusta, 6);
        espera.complete();
        await futuro;
        expect(inicio.visible(a).meGusta, 5);
        expect(inicio.visible(a).meGustaMio, isFalse);
      },
    );

    test('sin conexión el me gusta también se revierte', () async {
      publicaciones.falloMeGusta = const FalloApi(
        alerta: TipoAlerta.sinConexion,
      );
      final b = publicacionDe('b', meGusta: 2, meGustaMio: true);
      await inicio.alternarMeGusta(b);
      expect(inicio.visible(b).meGusta, 2);
      expect(inicio.visible(b).meGustaMio, isTrue);
    });

    test('un doble toque envía una sola solicitud', () async {
      final espera = publicaciones.esperaMeGusta = Completer<void>();
      final a = publicacionDe('a', meGusta: 5);
      final primero = inicio.alternarMeGusta(a);
      final segundo = inicio.alternarMeGusta(a);
      espera.complete();
      await Future.wait([primero, segundo]);
      expect(publicaciones.llamadasMeGusta, hasLength(1));
      expect(inicio.visible(a).meGusta, 6);
    });

    test('tras un me gusta confirmado se puede quitar', () async {
      final a = publicacionDe('a', meGusta: 5);
      await inicio.alternarMeGusta(a);
      await inicio.alternarMeGusta(a);
      expect(publicaciones.llamadasMeGusta.map((m) => m.dar), [true, false]);
      expect(inicio.visible(a).meGusta, 5);
      expect(inicio.visible(a).meGustaMio, isFalse);
    });

    test(
      'un me gusta dado desde Ver publicación se refleja en Inicio',
      () async {
        final a = publicacionDe('a', meGusta: 5);
        final otra = PublicacionController(publicaciones, 'a');
        await otra.cargar();
        await otra.alternarMeGusta();
        await Future<void>.delayed(Duration.zero);
        expect(inicio.visible(a).meGusta, 6);
        expect(inicio.visible(a).meGustaMio, isTrue);
        await otra.alternarMeGusta();
        await Future<void>.delayed(Duration.zero);
        expect(inicio.visible(a).meGusta, 5);
        expect(inicio.visible(a).meGustaMio, isFalse);
        otra.dispose();
      },
    );

    test(
      'un me gusta de otra pantalla actualiza también lo ya cambiado aquí',
      () async {
        final a = publicacionDe('a', meGusta: 5);
        await inicio.alternarMeGusta(a);
        expect(inicio.visible(a).meGusta, 6);
        final otra = PublicacionController(publicaciones, 'a');
        await otra.cargar();
        await otra.alternarMeGusta();
        await Future<void>.delayed(Duration.zero);
        expect(inicio.visible(a).meGustaMio, isFalse);
        expect(inicio.visible(a).meGusta, 5);
        otra.dispose();
      },
    );

    test(
      'un me gusta de otra pantalla no pisa el que está en camino',
      () async {
        final a = publicacionDe('a', meGusta: 5);
        final espera = publicaciones.esperaMeGusta = Completer<void>();
        final futuro = inicio.alternarMeGusta(a);
        publicaciones.esperaMeGusta = null;
        final otra = PublicacionController(publicaciones, 'a');
        await otra.cargar();
        await otra.alternarMeGusta();
        await Future<void>.delayed(Duration.zero);
        expect(inicio.visible(a).meGusta, 6);
        expect(inicio.visible(a).meGustaMio, isTrue);
        espera.complete();
        await futuro;
        expect(inicio.visible(a).meGusta, 6);
        otra.dispose();
      },
    );

    test(
      'un me gusta de otra pantalla se descarta al recargar la lista',
      () async {
        final a = publicacionDe('a', meGusta: 5);
        final otra = PublicacionController(publicaciones, 'a');
        await otra.cargar();
        await otra.alternarMeGusta();
        await Future<void>.delayed(Duration.zero);
        inicio.recargar();
        expect(inicio.visible(a).meGusta, 5);
        otra.dispose();
      },
    );

    test('actualizar trae de nuevo solo esa publicación', () async {
      publicaciones.lista[0] = publicaciones.lista[0].copyWith(comentarios: 4);
      await inicio.actualizar('a');
      expect(inicio.visible(publicacionDe('a')).comentarios, 4);
    });

    test('actualizar con una publicación que ya no existe no falla', () async {
      await inicio.actualizar('no-existe');
    });

    test('un cambio del repositorio descarta los cambios locales', () async {
      final a = publicacionDe('a', meGusta: 5);
      await inicio.alternarMeGusta(a);
      expect(inicio.visible(a).meGusta, 6);
      // Deja llegar el aviso del me gusta antes de publicar.
      await Future<void>.delayed(Duration.zero);
      await publicaciones.publicar(procesamientoId: 'n1', texto: '');
      expect(inicio.visible(a).meGusta, 5);
    });

    test(
      'las mías no llevan Seguir y las de otros dicen si las sigo',
      () async {
        final ajena = publicacionDe('a');
        final mia = publicacionDe('c', autor: autorPropio);
        expect(inicio.esMia(mia), isTrue);
        expect(inicio.loSigo(mia), isNull);
        expect(inicio.loSigo(ajena), isFalse);
        seguidos.seguidosLista.add(
          const Perfil(id: 'otro-id', usuario: 'beto_r', loSigo: true),
        );
        await inicio.cargarSeguidos();
        expect(inicio.loSigo(ajena), isTrue);
      },
    );

    test('seguir se ve al instante y se deshace si falla', () async {
      seguidos.fallo = const FalloApi(estado: 503);
      await inicio.seguir('otro-id');
      expect(inicio.loSigo(publicacionDe('a')), isFalse);
    });
  });

  group('PublicacionController', () {
    late PublicacionController control;

    Future<PublicacionController> abrir(String id) async {
      final c = PublicacionController(publicaciones, id);
      await c.cargar();
      return c;
    }

    test('carga la publicación', () async {
      control = await abrir('a');
      expect(control.publicacion!.id, 'a');
      expect(control.noExiste, isFalse);
    });

    test('un 404 la marca como inexistente', () async {
      control = await abrir('x');
      expect(control.publicacion, isNull);
      expect(control.noExiste, isTrue);
      expect(control.fallo, isFalse);
    });

    test('otro error ofrece reintentar', () async {
      publicaciones.fallo = const FalloApi(estado: 500);
      control = await abrir('a');
      expect(control.fallo, isTrue);
      expect(control.noExiste, isFalse);
      publicaciones.fallo = null;
      await control.cargar();
      expect(control.fallo, isFalse);
      expect(control.publicacion!.id, 'a');
    });

    test('el me gusta se ve al instante y se revierte si falla', () async {
      control = await abrir('a');
      publicaciones.falloMeGusta = const FalloApi(estado: 503);
      final espera = publicaciones.esperaMeGusta = Completer<void>();
      final futuro = control.alternarMeGusta();
      expect(control.publicacion!.meGustaMio, isTrue);
      expect(control.publicacion!.meGusta, 6);
      espera.complete();
      await futuro;
      expect(control.publicacion!.meGustaMio, isFalse);
      expect(control.publicacion!.meGusta, 5);
    });

    test('el me gusta confirmado usa el total del servidor', () async {
      control = await abrir('a');
      await control.alternarMeGusta();
      expect(control.publicacion!.meGustaMio, isTrue);
      expect(control.publicacion!.meGusta, 6);
      expect(publicaciones.llamadasMeGusta, [(id: 'a', dar: true)]);
    });

    test('un doble toque envía una sola solicitud', () async {
      control = await abrir('a');
      final espera = publicaciones.esperaMeGusta = Completer<void>();
      final primero = control.alternarMeGusta();
      final segundo = control.alternarMeGusta();
      espera.complete();
      await Future.wait([primero, segundo]);
      expect(publicaciones.llamadasMeGusta, hasLength(1));
    });
  });

  group('PublicarController', () {
    const foto = Foto(
      ruta: 'http://servidor/r/n1.jpg',
      filtro: Filtro.ups,
      procesamientoId: 'n1',
    );

    test('publica el procesamiento con el texto', () async {
      final control = PublicarController(publicaciones, foto);
      expect(
        await control.publicar('  [prueba] hola '),
        ResultadoPublicar.publicada,
      );
      expect(publicaciones.publicadas.single.procesamientoId, 'n1');
      expect(publicaciones.publicadas.single.privada, isFalse);
      expect(control.publicando, isFalse);
    });

    test('un doble toque publica una sola vez', () async {
      final control = PublicarController(publicaciones, foto);
      final primero = control.publicar('a');
      final segundo = await control.publicar('a');
      expect(segundo, isNull);
      expect(await primero, ResultadoPublicar.publicada);
      expect(publicaciones.publicadas, hasLength(1));
    });

    test('sin conexión se puede reintentar', () async {
      final control = PublicarController(publicaciones, foto);
      publicaciones.falloEscritura = const FalloApi(
        alerta: TipoAlerta.sinConexion,
      );
      expect(await control.publicar('a'), ResultadoPublicar.sinConexion);
      publicaciones.falloEscritura = null;
      expect(await control.publicar('a'), ResultadoPublicar.publicada);
    });

    test('ya publicada se distingue de un fallo', () async {
      final control = PublicarController(publicaciones, foto);
      publicaciones.falloEscritura = const FalloApi(
        estado: 409,
        codigo: 'ya_publicado',
      );
      expect(await control.publicar('a'), ResultadoPublicar.yaPublicada);
      publicaciones.falloEscritura = const FalloApi(
        estado: 409,
        codigo: 'procesamiento_no_listo',
      );
      expect(await control.publicar('a'), ResultadoPublicar.fallo);
    });

    test('un error inesperado es un fallo', () async {
      final control = PublicarController(_Roto(), foto);
      expect(await control.publicar('a'), ResultadoPublicar.fallo);
      expect(control.publicando, isFalse);
    });

    test(
      'publica el procesamiento del filtro elegido en ese momento',
      () async {
        final procesamientos = ProcesamientosFalsos();
        final editar = EditarController(
          procesamientos,
          const Foto(ruta: '/tmp/foto.jpg'),
        );
        addTearDown(editar.dispose);
        await editar.elegirFiltro(Filtro.media, nivel: nivelMedia);
        await editar.elegirFiltro(Filtro.ups);
        // Se vuelve de Publicar a Editar y se elige otra vez el primero.
        await editar.elegirFiltro(Filtro.media, nivel: nivelMedia);
        final control = PublicarController(publicaciones, editar.foto);
        expect(await control.publicar('a'), ResultadoPublicar.publicada);
        expect(publicaciones.publicadas.single.procesamientoId, 'n1');
        expect(procesamientos.peticiones, hasLength(2));
        // Y si se hubiera dejado el segundo, se publica ese.
        await editar.elegirFiltro(Filtro.ups);
        final otro = PublicarController(publicaciones, editar.foto);
        await otro.publicar('b');
        expect(publicaciones.publicadas.last.procesamientoId, 'n2');
      },
    );

    test('sin procesamiento no se envía nada', () async {
      final control = PublicarController(
        publicaciones,
        const Foto(ruta: '/tmp/foto.jpg'),
      );
      expect(await control.publicar('a'), ResultadoPublicar.fallo);
      expect(publicaciones.publicadas, isEmpty);
    });
  });

  group('EditarController', () {
    test('solo una foto con filtro aplicado se puede publicar', () async {
      final procesamientos = ProcesamientosFalsos();
      final editar = EditarController(
        procesamientos,
        const Foto(ruta: '/tmp/foto.jpg'),
      );
      expect(editar.sePuedePublicar, isFalse);
      await editar.elegirFiltro(Filtro.ups);
      expect(editar.sePuedePublicar, isTrue);
      expect(editar.foto.procesamientoId, isNotNull);
      await editar.elegirFiltro(Filtro.original);
      expect(editar.sePuedePublicar, isFalse);
      editar.dispose();
    });
  });

  group('EditarPublicacionController', () {
    late EditarPublicacionController control;

    Future<void> abrir(String id) async {
      control = EditarPublicacionController(publicaciones, id);
      await Future<void>.delayed(Duration.zero);
    }

    setUp(() {
      publicaciones.lista.add(
        publicacionDe('m', autor: autorPropio, texto: 'antes'),
      );
    });

    test('carga la publicación y su privacidad', () async {
      await abrir('m');
      expect(control.publicacion!.texto, 'antes');
      expect(control.privada, isFalse);
    });

    test('guardar envía en una petición solo lo que cambió', () async {
      await abrir('m');
      control.cambiarPrivada(true);
      expect(await control.guardar(' nuevo '), isTrue);
      expect(publicaciones.actualizadas, [
        (id: 'm', texto: 'nuevo', privada: true),
      ]);
      expect(control.publicacion!.texto, 'nuevo');
      expect(control.publicacion!.privada, isTrue);
    });

    test('un texto igual no se envía', () async {
      await abrir('m');
      control.cambiarPrivada(true);
      await control.guardar('antes');
      expect(publicaciones.actualizadas.single.texto, isNull);
    });

    test('sin cambios no se envía nada', () async {
      await abrir('m');
      expect(await control.guardar('antes'), isTrue);
      expect(publicaciones.actualizadas, isEmpty);
    });

    test('borrar el texto lo envía vacío', () async {
      await abrir('m');
      await control.guardar('   ');
      expect(publicaciones.actualizadas.single.texto, '');
    });

    test('si el servidor falla, no se guarda', () async {
      await abrir('m');
      publicaciones.falloEscritura = const FalloApi(estado: 403);
      expect(await control.guardar('otro'), isFalse);
      expect(control.guardando, isFalse);
    });

    test('eliminar quita la publicación', () async {
      await abrir('m');
      expect(await control.eliminar(), isTrue);
      expect(publicaciones.eliminadas, ['m']);
      expect(publicaciones.lista.any((p) => p.id == 'm'), isFalse);
    });

    test('si eliminar falla, la publicación sigue', () async {
      await abrir('m');
      publicaciones.falloEscritura = const FalloApi(estado: 500);
      expect(await control.eliminar(), isFalse);
      expect(control.eliminando, isFalse);
    });

    test('si no carga, ofrece reintentar', () async {
      publicaciones.fallo = const FalloApi(estado: 500);
      await abrir('m');
      expect(control.fallo, isTrue);
      publicaciones.fallo = null;
      await control.cargar();
      expect(control.fallo, isFalse);
      expect(control.publicacion!.id, 'm');
    });
  });

  group('MisPublicacionesController', () {
    late MisPublicacionesController control;

    setUp(() {
      control = MisPublicacionesController(perfiles, publicaciones);
    });
    tearDown(() => control.dispose());

    test('pide mis publicaciones, también las privadas', () async {
      final pagina = await control.pagina(null);
      expect(pagina.elementos.map((p) => p.id), ['c', 'd']);
      expect(publicaciones.paginasUsuario, ['yo-id:']);
    });

    test('la privacidad cambia al instante y se confirma', () async {
      final c = publicacionDe('c', autor: autorPropio);
      final futuro = control.alternarPrivacidad(c);
      expect(control.visible(c).privada, isTrue);
      await futuro;
      expect(control.visible(c).privada, isTrue);
      expect(publicaciones.actualizadas, [
        (id: 'c', texto: null, privada: true),
      ]);
    });

    test('si falla, la privacidad vuelve a como estaba', () async {
      publicaciones.falloEscritura = const FalloApi(estado: 503);
      final c = publicacionDe('c', autor: autorPropio);
      await control.alternarPrivacidad(c);
      expect(control.visible(c).privada, isFalse);
    });

    test('un doble toque envía una sola solicitud', () async {
      final c = publicacionDe('c', autor: autorPropio);
      await Future.wait([
        control.alternarPrivacidad(c),
        control.alternarPrivacidad(c),
      ]);
      expect(publicaciones.actualizadas, hasLength(1));
    });
  });

  group('PerfilController y OtroPerfilController', () {
    test('mi perfil pide mis publicaciones por página', () async {
      final control = PerfilController(perfiles, publicaciones);
      await Future<void>.delayed(Duration.zero);
      expect(control.perfil!.id, 'yo-id');
      final pagina = await control.pagina(null);
      expect(pagina.elementos.map((p) => p.id), ['c', 'd']);
      control.dispose();
    });

    test('mi perfil muestra al instante lo recordado y lo refresca', () async {
      await perfiles.miPerfil(); // primera apertura: queda recordado
      perfiles.propio = perfilPropio.copyWith(nombre: 'Nombre nuevo');
      final control = PerfilController(perfiles, publicaciones);
      expect(control.perfil!.nombre, 'Ana Paz'); // sin esperar a la red
      await Future<void>.delayed(Duration.zero);
      expect(control.perfil!.nombre, 'Nombre nuevo');
      control.dispose();
    });

    test('una edición del perfil llega a la cabecera sin recargar', () async {
      await perfiles.miPerfil();
      final control = PerfilController(perfiles, publicaciones);
      await Future<void>.delayed(Duration.zero);
      await perfiles.actualizar(nombre: 'Editado', descripcion: 'x');
      await perfiles.miPerfil();
      expect(control.perfil!.nombre, 'Editado');
      control.dispose();
    });

    test('tras cerrar la sesión el perfil nuevo no ve el anterior', () async {
      await perfiles.miPerfil();
      perfiles.olvidar();
      final control = PerfilController(perfiles, publicaciones);
      expect(control.perfil, isNull);
      expect(control.cargando, isTrue);
      control.dispose();
    });

    test('el perfil de otra persona solo trae las públicas', () async {
      perfiles.otros['otro-id'] = perfilPropio.copyWith();
      publicaciones.lista.add(publicacionDe('e', privada: true));
      final control = OtroPerfilController(
        perfiles,
        publicaciones,
        seguidos,
        'otro-id',
      );
      final pagina = await control.pagina(null);
      expect(pagina.elementos.map((p) => p.id), ['a', 'b']);
      expect(publicaciones.paginasUsuario, ['otro-id:']);
      control.dispose();
    });

    test('un cambio del repositorio vuelve a pedir mi perfil', () async {
      final control = PerfilController(perfiles, publicaciones);
      await Future<void>.delayed(Duration.zero);
      perfiles.propio = perfilPropio.copyWith(nombre: 'Otro nombre');
      await publicaciones.publicar(procesamientoId: 'n1', texto: '');
      await Future<void>.delayed(Duration.zero);
      expect(control.perfil!.nombre, 'Otro nombre');
      control.dispose();
    });
  });

  group('ComentariosController', () {
    late ComentariosFalsos comentarios;
    late ComentariosController control;

    setUp(() {
      comentarios = ComentariosFalsos(
        comentarios: [
          for (var i = 0; i < 25; i++) comentarioDe('c$i', texto: 'texto $i'),
        ],
      );
      control = ComentariosController(comentarios, 'p1');
    });
    tearDown(() => control.dispose());

    test(
      'pide cada página con su cursor, del más antiguo al más nuevo',
      () async {
        final primera = await control.pagina(null);
        expect(primera.elementos.first.id, 'c0');
        expect(primera.elementos, hasLength(20));
        final segunda = await control.pagina(primera.siguienteCursor);
        expect(segunda.elementos.map((c) => c.id), [
          'c20',
          'c21',
          'c22',
          'c23',
          'c24',
        ]);
        expect(comentarios.paginas, [null, '20']);
      },
    );

    test(
      'un comentario nuevo queda al final y se envía sin espacios',
      () async {
        expect(await control.enviar('  [prueba] hola  '), isTrue);
        expect(comentarios.enviados, ['  [prueba] hola  ']);
        expect(control.alFinal.single.texto, '[prueba] hola');
        expect(control.enviando, isFalse);
      },
    );

    test('un texto vacío no se envía', () async {
      expect(await control.enviar('   '), isFalse);
      expect(comentarios.enviados, isEmpty);
    });

    test('un doble toque envía una sola vez', () async {
      final espera = comentarios.espera = Completer<void>();
      final primero = control.enviar('a');
      final segundo = await control.enviar('a');
      expect(segundo, isFalse);
      espera.complete();
      expect(await primero, isTrue);
      expect(comentarios.enviados, hasLength(1));
    });

    test('si el servidor lo rechaza, queda el aviso de fallo', () async {
      comentarios.falloEscritura = const FalloApi(estado: 404);
      expect(await control.enviar('a'), isFalse);
      expect(control.falloEnvio, isTrue);
      expect(control.alFinal, isEmpty);
      expect(control.enviando, isFalse);
    });

    test('el aviso de fallo se borra al editar o al enviar de nuevo', () async {
      comentarios.falloEscritura = const FalloApi(estado: 503);
      await control.enviar('a');
      control.limpiarFallo();
      expect(control.falloEnvio, isFalse);
      await control.enviar('a');
      expect(control.falloEnvio, isTrue);
      comentarios.falloEscritura = null;
      expect(await control.enviar('a'), isTrue);
      expect(control.falloEnvio, isFalse);
    });

    test('sin conexión también queda el aviso de fallo', () async {
      comentarios.falloEscritura = const FalloApi(
        alerta: TipoAlerta.sinConexion,
      );
      expect(await control.enviar('a'), isFalse);
      expect(control.falloEnvio, isTrue);
    });

    test(
      'cuando una página trae el comentario, ya no se repite al final',
      () async {
        await control.enviar('mío');
        expect(control.alFinal, hasLength(1));
        // Una página posterior ya lo incluye.
        final id = comentarios.lista.last.id;
        comentarios.lista
          ..removeLast()
          ..insert(0, comentarioDe(id, texto: 'mío'));
        await control.pagina(null);
        expect(control.alFinal, isEmpty);
      },
    );
  });
}

/// Un repositorio que falla con un error que no es de la API.
class _Roto extends PublicacionesFalsas {
  @override
  Future<Never> publicar({
    required String procesamientoId,
    required String texto,
    bool privada = false,
  }) async => throw StateError('error inesperado');
}
