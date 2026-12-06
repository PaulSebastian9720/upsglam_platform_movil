import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/nivel_filtro.dart';
import 'package:upsglam_movil/modelos/resultado_filtro.dart';
import 'package:upsglam_movil/paginas/editar/editar_controller.dart';

import '../repositorios_falsos.dart';

void main() {
  late ProcesamientosFalsos procesamientos;
  late EditarController editar;

  setUp(() {
    procesamientos = ProcesamientosFalsos();
    editar = EditarController(procesamientos, const Foto(ruta: 'foto.webp'));
  });

  tearDown(() => editar.dispose());

  test('empieza en Original con la foto sin procesar', () {
    expect(editar.elegido, Filtro.original);
    expect(editar.foto.ruta, 'foto.webp');
    expect(editar.resultado, isNull);
    expect(editar.aplicando, isNull);
    expect(procesamientos.aplicados, isEmpty);
  });

  group('aplicar un filtro', () {
    test(
      'envía la foto original con el filtro y muestra el resultado',
      () async {
        final resultado = await editar.elegirFiltro(Filtro.ups);
        expect(resultado, ResultadoFiltro.aplicado);
        expect(procesamientos.aplicados, [
          (ruta: 'foto.webp', filtro: Filtro.ups),
        ]);
        expect(editar.elegido, Filtro.ups);
        expect(editar.aplicando, isNull);
        expect(editar.resultado!.resultadoClave, 'resultados/yo-id/n1.jpg');
        // La foto que se publica es el resultado y recuerda su procesamiento.
        expect(editar.foto.ruta, 'http://servidor/r/n1.jpg?firma=1');
        expect(editar.foto.filtro, Filtro.ups);
        expect(editar.foto.procesamientoId, 'n1');
        expect(editar.rutaOriginal, 'foto.webp');
      },
    );

    test('mientras espera, la rueda queda marcada y aplicando', () async {
      procesamientos.espera = Completer<void>();
      final futuro = editar.elegirFiltro(Filtro.media, nivel: nivelMedia);
      await Future<void>.delayed(Duration.zero);
      expect(editar.aplicando, Filtro.media);
      expect(editar.elegido, Filtro.media);
      expect(editar.foto.ruta, 'foto.webp');
      procesamientos.espera!.complete();
      await futuro;
      expect(editar.aplicando, isNull);
    });

    test('un doble toque envía una sola solicitud', () async {
      procesamientos.espera = Completer<void>();
      final primero = editar.elegirFiltro(Filtro.ups);
      final segundo = editar.elegirFiltro(Filtro.ups);
      expect(await segundo, isNull);
      procesamientos.espera!.complete();
      expect(await primero, ResultadoFiltro.aplicado);
      expect(procesamientos.aplicados, hasLength(1));
    });

    test('otro filtro mientras uno se aplica no envía nada', () async {
      procesamientos.espera = Completer<void>();
      final primero = editar.elegirFiltro(Filtro.ups);
      expect(
        await editar.elegirFiltro(Filtro.cromatica, nivel: nivelCromatica),
        isNull,
      );
      procesamientos.espera!.complete();
      await primero;
      expect(procesamientos.aplicados.map((a) => a.filtro), [Filtro.ups]);
      expect(editar.elegido, Filtro.ups);
    });

    test('tocar el filtro ya aplicado no lo pide otra vez', () async {
      await editar.elegirFiltro(Filtro.ups);
      expect(await editar.elegirFiltro(Filtro.ups), isNull);
      expect(procesamientos.aplicados, hasLength(1));
    });

    test('cambiar de filtro envía el id del primero y no la foto', () async {
      await editar.elegirFiltro(Filtro.ups);
      await editar.elegirFiltro(Filtro.nitidez, nivel: nivelNitidez);
      expect(procesamientos.peticiones, [
        (ruta: 'foto.webp', originalDe: null, filtro: Filtro.ups),
        (ruta: null, originalDe: 'n1', filtro: Filtro.nitidez),
      ]);
      expect(editar.foto.procesamientoId, 'n2');
      expect(editar.foto.filtro, Filtro.nitidez);
      expect(editar.rutaOriginal, 'foto.webp');
    });

    test('Original vuelve a la foto sin enviar nada', () async {
      await editar.elegirFiltro(Filtro.ups);
      expect(
        await editar.elegirFiltro(Filtro.original),
        ResultadoFiltro.aplicado,
      );
      expect(procesamientos.aplicados, hasLength(1));
      expect(editar.elegido, Filtro.original);
      expect(editar.resultado, isNull);
      expect(editar.foto.ruta, 'foto.webp');
      expect(editar.foto.procesamientoId, isNull);
    });
  });

  group('filtros ya aplicados', () {
    test('Media, UPS y Media envía dos solicitudes y la tercera elección '
        'muestra lo guardado', () async {
      await editar.elegirFiltro(Filtro.media, nivel: nivelMedia);
      await editar.elegirFiltro(Filtro.ups);
      expect(editar.foto.procesamientoId, 'n2');
      expect(
        await editar.elegirFiltro(Filtro.media, nivel: nivelMedia),
        ResultadoFiltro.aplicado,
      );
      expect(procesamientos.peticiones, hasLength(2));
      expect(editar.elegido, Filtro.media);
      expect(editar.aplicando, isNull);
      expect(editar.foto.procesamientoId, 'n1');
      expect(editar.foto.filtro, Filtro.media);
      expect(editar.foto.ruta, 'http://servidor/r/n1.jpg?firma=1');
      expect(editar.resultado!.id, 'n1');
      expect(editar.sePuedePublicar, isTrue);
    });

    test('volver a un filtro avisa a quien escucha y no espera', () async {
      await editar.elegirFiltro(Filtro.media, nivel: nivelMedia);
      await editar.elegirFiltro(Filtro.ups);
      var avisos = 0;
      editar.addListener(() => avisos++);
      await editar.elegirFiltro(Filtro.media, nivel: nivelMedia);
      expect(avisos, 1);
      expect(editar.aplicando, isNull);
    });

    test('pasar por Original no pierde los filtros guardados', () async {
      await editar.elegirFiltro(Filtro.media, nivel: nivelMedia);
      await editar.elegirFiltro(Filtro.original);
      await editar.elegirFiltro(Filtro.media, nivel: nivelMedia);
      expect(procesamientos.peticiones, hasLength(1));
      expect(editar.foto.procesamientoId, 'n1');
      // Un filtro nuevo, tras volver de Original, parte del primero.
      await editar.elegirFiltro(Filtro.original);
      await editar.elegirFiltro(Filtro.cromatica, nivel: nivelCromatica);
      expect(procesamientos.peticiones.last, (
        ruta: null,
        originalDe: 'n1',
        filtro: Filtro.cromatica,
      ));
    });

    test('desde el segundo filtro siempre envía el mismo origen', () async {
      await editar.elegirFiltro(Filtro.media, nivel: nivelMedia);
      await editar.elegirFiltro(Filtro.ups);
      await editar.elegirFiltro(Filtro.cromatica, nivel: nivelCromatica);
      expect(procesamientos.peticiones.map((p) => p.originalDe), [
        null,
        'n1',
        'n1',
      ]);
      expect(procesamientos.peticiones.skip(1).map((p) => p.ruta), [
        null,
        null,
      ]);
    });

    test('si el primero falló, el siguiente vuelve a subir la foto', () async {
      procesamientos
        ..fallo = const FalloApi(estado: 502, codigo: 'error_procesamiento')
        ..fallosPendientes = 1;
      expect(
        await editar.elegirFiltro(Filtro.media, nivel: nivelMedia),
        ResultadoFiltro.fallo,
      );
      expect(editar.guardados, 0);
      expect(await editar.elegirFiltro(Filtro.ups), ResultadoFiltro.aplicado);
      expect(
        await editar.elegirFiltro(Filtro.cromatica, nivel: nivelCromatica),
        ResultadoFiltro.aplicado,
      );
      expect(procesamientos.peticiones, [
        (ruta: 'foto.webp', originalDe: null, filtro: Filtro.media),
        (ruta: 'foto.webp', originalDe: null, filtro: Filtro.ups),
        (ruta: null, originalDe: 'n1', filtro: Filtro.cromatica),
      ]);
    });

    test('un filtro que falla no se guarda y se puede reintentar', () async {
      await editar.elegirFiltro(Filtro.media, nivel: nivelMedia);
      procesamientos
        ..fallo = const FalloApi(
          estado: 429,
          alerta: TipoAlerta.servidorOcupado,
        )
        ..fallosPendientes = 1;
      expect(
        await editar.elegirFiltro(Filtro.ups),
        ResultadoFiltro.servidorOcupado,
      );
      expect(editar.guardados, 1);
      expect(editar.elegido, Filtro.media);
      expect(await editar.elegirFiltro(Filtro.ups), ResultadoFiltro.aplicado);
      expect(editar.guardados, 2);
    });

    test('si el servidor ya no encuentra el origen, sube la foto de nuevo y '
        'descarta lo guardado', () async {
      await editar.elegirFiltro(Filtro.media, nivel: nivelMedia);
      // El origen desaparece del servidor.
      procesamientos.historialLista.clear();
      expect(await editar.elegirFiltro(Filtro.ups), ResultadoFiltro.aplicado);
      expect(procesamientos.peticiones.skip(1).toList(), [
        (ruta: null, originalDe: 'n1', filtro: Filtro.ups),
        (ruta: 'foto.webp', originalDe: null, filtro: Filtro.ups),
      ]);
      expect(editar.foto.procesamientoId, 'n2');
      expect(editar.guardados, 1);
    });

    test('un 404 que no es del origen no se repite', () async {
      await editar.elegirFiltro(Filtro.media, nivel: nivelMedia);
      procesamientos
        ..fallo = const FalloApi(estado: 404, codigo: 'no_encontrado')
        ..fallosPendientes = 2;
      expect(await editar.elegirFiltro(Filtro.ups), ResultadoFiltro.fallo);
      expect(procesamientos.peticiones, hasLength(3));
      expect(editar.elegido, Filtro.media);
    });

    test('un 409 procesamiento_en_curso no rompe la pantalla', () async {
      await editar.elegirFiltro(Filtro.media, nivel: nivelMedia);
      procesamientos
        ..fallo = const FalloApi(estado: 409, codigo: 'procesamiento_en_curso')
        ..fallosPendientes = 1;
      expect(await editar.elegirFiltro(Filtro.ups), ResultadoFiltro.enCurso);
      expect(editar.aplicando, isNull);
      expect(editar.elegido, Filtro.media);
      expect(editar.foto.procesamientoId, 'n1');
      expect(editar.guardados, 1);
      // Pasados unos segundos, el mismo filtro se puede pedir otra vez.
      expect(await editar.elegirFiltro(Filtro.ups), ResultadoFiltro.aplicado);
      expect(editar.foto.procesamientoId, 'n2');
    });

    test('otro 409 no es procesamiento en curso', () async {
      procesamientos.fallo = const FalloApi(
        estado: 409,
        codigo: 'ya_publicado',
      );
      expect(await editar.elegirFiltro(Filtro.ups), ResultadoFiltro.fallo);
    });

    test('al cerrar el controlador se descarta todo lo guardado', () async {
      final cerrado = EditarController(
        procesamientos,
        const Foto(ruta: 'a.webp'),
      );
      await cerrado.elegirFiltro(Filtro.media, nivel: nivelMedia);
      await cerrado.elegirFiltro(Filtro.ups);
      expect(cerrado.guardados, 2);
      cerrado.dispose();
      expect(cerrado.guardados, 0);
      // Una foto nueva, con su propio controlador, empieza sin nada.
      final otra = EditarController(procesamientos, const Foto(ruta: 'b.webp'));
      await otra.elegirFiltro(Filtro.media, nivel: nivelMedia);
      expect(procesamientos.peticiones.last, (
        ruta: 'b.webp',
        originalDe: null,
        filtro: Filtro.media,
      ));
      otra.dispose();
    });

    test(
      'una respuesta que llega con la pantalla cerrada no se guarda',
      () async {
        final otro = EditarController(
          procesamientos,
          const Foto(ruta: 'x.webp'),
        );
        procesamientos.espera = Completer<void>();
        final futuro = otro.elegirFiltro(Filtro.ups);
        otro.dispose();
        procesamientos.espera!.complete();
        await futuro;
        expect(otro.guardados, 0);
      },
    );
  });

  group('niveles de un filtro', () {
    NivelFiltro nivel(Filtro filtro, String nombre) =>
        filtro.niveles.firstWhere((n) => n.nombre == nombre);

    test('tocar la rueda abre la fila sin marcar nivel ni llamar al servidor '
        'y deja la foto como estaba', () async {
      expect(await editar.elegirFiltro(Filtro.nitidez), isNull);
      expect(procesamientos.peticiones, isEmpty);
      expect(editar.abierto, Filtro.nitidez);
      expect(editar.elegido, Filtro.nitidez);
      expect(editar.marcado, isNull);
      expect(editar.aplicando, isNull);
      expect(editar.foto.filtro, Filtro.original);
      expect(editar.sePuedePublicar, isFalse);
    });

    test(
      'al abrir un filtro ya aplicado no queda ningún nivel marcado',
      () async {
        await editar.elegirFiltro(
          Filtro.laplaciano,
          nivel: nivel(Filtro.laplaciano, 'Bajo'),
        );
        expect(editar.marcado?.nombre, 'Bajo');
        await editar.elegirFiltro(Filtro.laplaciano);
        expect(editar.abierto, Filtro.laplaciano);
        expect(editar.marcado, isNull);
        // La foto sigue siendo la aplicada y se puede publicar.
        expect(editar.foto.procesamientoId, 'n1');
        expect(editar.sePuedePublicar, isTrue);
        expect(procesamientos.peticiones, hasLength(1));
      },
    );

    test('tocar una miniatura aplica ese nivel y la deja marcada', () async {
      final fuerte = nivel(Filtro.laplaciano, 'Fuerte');
      await editar.elegirFiltro(Filtro.laplaciano);
      final resultado = await editar.elegirFiltro(
        Filtro.laplaciano,
        nivel: fuerte,
      );
      expect(resultado, ResultadoFiltro.aplicado);
      expect(procesamientos.peticiones, [
        (ruta: 'foto.webp', originalDe: null, filtro: Filtro.laplaciano),
      ]);
      expect(procesamientos.niveles, ['8']);
      expect(editar.marcado, fuerte);
      expect(editar.resultado!.parametros, {'intensidad': '8'});
      expect(editar.foto.procesamientoId, 'n1');
      expect(editar.foto.filtro, Filtro.laplaciano);
      expect(editar.sePuedePublicar, isTrue);
    });

    test('mientras aplica, la miniatura tocada queda marcada y todo lo demás '
        'no envía nada', () async {
      final bajo = nivel(Filtro.laplaciano, 'Bajo');
      procesamientos.espera = Completer<void>();
      final futuro = editar.elegirFiltro(Filtro.laplaciano, nivel: bajo);
      expect(editar.aplicando, Filtro.laplaciano);
      expect(editar.aplicandoNivel, bajo);
      expect(editar.marcado, bajo);
      expect(editar.sePuedePublicar, isFalse);
      // Otra miniatura, otra rueda con niveles y UPS no hacen nada.
      expect(
        await editar.elegirFiltro(
          Filtro.laplaciano,
          nivel: nivel(Filtro.laplaciano, 'Fuerte'),
        ),
        isNull,
      );
      expect(await editar.elegirFiltro(Filtro.cromatica), isNull);
      expect(await editar.elegirFiltro(Filtro.ups), isNull);
      expect(editar.abierto, Filtro.laplaciano);
      procesamientos.espera!.complete();
      await futuro;
      expect(procesamientos.peticiones, hasLength(1));
      expect(editar.aplicandoNivel, isNull);
      expect(editar.marcado, bajo);
    });

    test('Laplaciano Bajo, Fuerte y Bajo envía dos solicitudes con su valor '
        'y la tercera muestra lo guardado', () async {
      final bajo = nivel(Filtro.laplaciano, 'Bajo');
      final fuerte = nivel(Filtro.laplaciano, 'Fuerte');
      await editar.elegirFiltro(Filtro.laplaciano, nivel: bajo);
      await editar.elegirFiltro(Filtro.laplaciano, nivel: fuerte);
      expect(editar.foto.procesamientoId, 'n2');
      expect(
        await editar.elegirFiltro(Filtro.laplaciano, nivel: bajo),
        ResultadoFiltro.aplicado,
      );
      expect(procesamientos.niveles, ['4', '8']);
      expect(procesamientos.peticiones, [
        (ruta: 'foto.webp', originalDe: null, filtro: Filtro.laplaciano),
        (ruta: null, originalDe: 'n1', filtro: Filtro.laplaciano),
      ]);
      expect(editar.foto.procesamientoId, 'n1');
      expect(editar.marcado, bajo);
      expect(editar.guardados, 2);
    });

    test('volver a un nivel aplicado no envía nada, tras otro filtro y tras '
        'pasar por Original', () async {
      final fuerte = nivel(Filtro.relieve, 'Fuerte');
      await editar.elegirFiltro(Filtro.relieve, nivel: fuerte);
      await editar.elegirFiltro(Filtro.cromatica, nivel: nivelCromatica);
      await editar.elegirFiltro(Filtro.original);
      await editar.elegirFiltro(Filtro.relieve);
      await editar.elegirFiltro(Filtro.relieve, nivel: fuerte);
      expect(procesamientos.peticiones, hasLength(2));
      expect(editar.foto.procesamientoId, 'n1');
      expect(editar.marcado, fuerte);
    });

    test('tocar el nivel que ya se ve lo marca sin pedir nada', () async {
      final medio = nivel(Filtro.media, 'Medio');
      await editar.elegirFiltro(Filtro.media, nivel: medio);
      await editar.elegirFiltro(Filtro.media);
      expect(editar.marcado, isNull);
      var avisos = 0;
      editar.addListener(() => avisos++);
      expect(await editar.elegirFiltro(Filtro.media, nivel: medio), isNull);
      expect(editar.marcado, medio);
      expect(avisos, 1);
      expect(procesamientos.peticiones, hasLength(1));
    });

    test('el mismo nivel de otro filtro es otra variante', () async {
      // Nitidez y Relieve usan los mismos números de intensidad.
      await editar.elegirFiltro(
        Filtro.nitidez,
        nivel: nivel(Filtro.nitidez, 'Fuerte'),
      );
      await editar.elegirFiltro(
        Filtro.relieve,
        nivel: nivel(Filtro.relieve, 'Fuerte'),
      );
      expect(procesamientos.niveles, ['1.5', '1.5']);
      expect(procesamientos.peticiones, hasLength(2));
      expect(editar.guardados, 2);
    });

    test(
      'UPS no tiene niveles: tocar la rueda lo aplica y cierra la fila',
      () async {
        await editar.elegirFiltro(Filtro.laplaciano);
        expect(editar.abierto, Filtro.laplaciano);
        expect(await editar.elegirFiltro(Filtro.ups), ResultadoFiltro.aplicado);
        expect(procesamientos.niveles, [null]);
        expect(editar.abierto, isNull);
        expect(editar.marcado, isNull);
        expect(editar.elegido, Filtro.ups);
        expect(editar.foto.procesamientoId, 'n1');
      },
    );

    test('Publicar lleva la variante elegida en ese momento', () async {
      final bajo = nivel(Filtro.laplaciano, 'Bajo');
      final fuerte = nivel(Filtro.laplaciano, 'Fuerte');
      await editar.elegirFiltro(Filtro.laplaciano, nivel: bajo);
      await editar.elegirFiltro(Filtro.laplaciano, nivel: fuerte);
      expect(editar.foto.procesamientoId, 'n2');
      await editar.elegirFiltro(Filtro.laplaciano, nivel: bajo);
      expect(editar.foto.procesamientoId, 'n1');
      expect(editar.foto.filtro, Filtro.laplaciano);
    });

    test('un nivel que falla no se guarda, se puede reintentar y la fila '
        'sigue abierta sin marca', () async {
      final bajo = nivel(Filtro.media, 'Bajo');
      procesamientos
        ..fallo = const FalloApi(
          estado: 429,
          alerta: TipoAlerta.servidorOcupado,
        )
        ..fallosPendientes = 1;
      expect(
        await editar.elegirFiltro(Filtro.media, nivel: bajo),
        ResultadoFiltro.servidorOcupado,
      );
      expect(editar.abierto, Filtro.media);
      expect(editar.marcado, isNull);
      expect(editar.guardados, 0);
      expect(
        await editar.elegirFiltro(Filtro.media, nivel: bajo),
        ResultadoFiltro.aplicado,
      );
      expect(procesamientos.niveles, ['bajo', 'bajo']);
      expect(editar.marcado, bajo);
    });

    test(
      'un 404 del origen sube la foto de nuevo con el mismo nivel',
      () async {
        await editar.elegirFiltro(Filtro.ups);
        procesamientos.historialLista.clear();
        final fuerte = nivel(Filtro.nitidez, 'Fuerte');
        await editar.elegirFiltro(Filtro.nitidez, nivel: fuerte);
        expect(procesamientos.peticiones.skip(1).toList(), [
          (ruta: null, originalDe: 'n1', filtro: Filtro.nitidez),
          (ruta: 'foto.webp', originalDe: null, filtro: Filtro.nitidez),
        ]);
        expect(procesamientos.niveles.skip(1), ['1.5', '1.5']);
      },
    );
  });

  group('cuando el servidor responde con error', () {
    final casos = {
      ResultadoFiltro.archivoNoValido: const FalloApi(
        estado: 415,
        codigo: 'formato_no_admitido',
        alerta: TipoAlerta.archivoNoValido,
      ),
      ResultadoFiltro.fotoMuyGrande: const FalloApi(
        estado: 413,
        codigo: 'archivo_muy_grande',
        alerta: TipoAlerta.fotoMuyGrande,
      ),
      ResultadoFiltro.servidorOcupado: const FalloApi(
        estado: 429,
        codigo: 'cola_llena',
        alerta: TipoAlerta.servidorOcupado,
      ),
      ResultadoFiltro.filtrosNoDisponibles: const FalloApi(
        estado: 503,
        codigo: 'gpu_no_disponible',
        alerta: TipoAlerta.filtrosNoDisponibles,
      ),
      ResultadoFiltro.sinConexion: const FalloApi(
        alerta: TipoAlerta.sinConexion,
      ),
      ResultadoFiltro.fotoMuyPequena: const FalloApi(
        estado: 422,
        codigo: 'imagen_muy_pequena',
      ),
      ResultadoFiltro.fallo: const FalloApi(
        estado: 502,
        codigo: 'error_procesamiento',
      ),
    };

    for (final MapEntry(key: esperado, value: fallo) in casos.entries) {
      test('${fallo.estado ?? 'sin respuesta'} es $esperado y vuelve a lo '
          'anterior', () async {
        procesamientos.fallo = fallo;
        expect(
          await editar.elegirFiltro(Filtro.relieve, nivel: nivelRelieve),
          esperado,
        );
        expect(editar.aplicando, isNull);
        // La fila del filtro sigue abierta, sin nivel marcado, y la foto es
        // la de antes.
        expect(editar.abierto, Filtro.relieve);
        expect(editar.marcado, isNull);
        expect(editar.foto.filtro, Filtro.original);
        expect(editar.resultado, isNull);
        expect(editar.foto.ruta, 'foto.webp');
      });
    }

    test('conserva el filtro anterior ya aplicado', () async {
      await editar.elegirFiltro(Filtro.ups);
      procesamientos.fallo = const FalloApi(estado: 429);
      await editar.elegirFiltro(Filtro.cromatica, nivel: nivelCromatica);
      expect(editar.foto.filtro, Filtro.ups);
      expect(editar.foto.procesamientoId, 'n1');
      expect(editar.marcado, isNull);
    });

    test('reintentar envía la misma foto y el mismo filtro', () async {
      procesamientos
        ..fallo = const FalloApi(
          estado: 429,
          alerta: TipoAlerta.servidorOcupado,
        )
        ..fallosPendientes = 1;
      expect(
        await editar.elegirFiltro(Filtro.laplaciano, nivel: nivelLaplaciano),
        ResultadoFiltro.servidorOcupado,
      );
      expect(
        await editar.elegirFiltro(Filtro.laplaciano, nivel: nivelLaplaciano),
        ResultadoFiltro.aplicado,
      );
      expect(procesamientos.aplicados, [
        (ruta: 'foto.webp', filtro: Filtro.laplaciano),
        (ruta: 'foto.webp', filtro: Filtro.laplaciano),
      ]);
      expect(editar.elegido, Filtro.laplaciano);
      expect(editar.rutaOriginal, 'foto.webp');
    });

    test('un error que no es de la API es un fallo', () async {
      procesamientos.errorInesperado = StateError('x');
      expect(await editar.elegirFiltro(Filtro.ups), ResultadoFiltro.fallo);
      expect(editar.aplicando, isNull);
    });
  });

  test('si la pantalla se cierra mientras espera, no lanza', () async {
    final otro = EditarController(procesamientos, const Foto(ruta: 'x.webp'));
    procesamientos.espera = Completer<void>();
    final futuro = otro.elegirFiltro(Filtro.ups);
    otro.dispose();
    procesamientos.espera!.complete();
    expect(await futuro, ResultadoFiltro.aplicado);
  });
}
