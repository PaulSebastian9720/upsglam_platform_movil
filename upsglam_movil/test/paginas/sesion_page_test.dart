import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:upsglam_movil/app.dart';
import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/modelos/fallo_sesion.dart';
import 'package:upsglam_movil/paginas/configuracion/configuracion_page.dart';
import 'package:upsglam_movil/paginas/inicio/aviso_publicaciones_nuevas.dart';
import 'package:upsglam_movil/paginas/inicio/inicio_page.dart';
import 'package:upsglam_movil/paginas/perfil/perfil_page.dart';
import 'package:upsglam_movil/paginas/login/login_page.dart';
import 'package:upsglam_movil/paginas/registro/registro_page.dart';
import 'package:upsglam_movil/rutas/rutas.dart';

import '../fotos_falsas.dart';
import '../sesion_falsa.dart';
import '../repositorios_falsos.dart';

void main() {
  late SesionFalsa sesion;
  late PublicacionesFalsas publicaciones;

  Future<void> abrir(WidgetTester tester, {bool conSesion = false}) async {
    sesion = SesionFalsa(conSesion: conSesion);
    publicaciones = PublicacionesFalsas();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UpsGlamApp(
        sesion: sesion,
        perfiles: PerfilesFalsos(),
        seguidos: SeguidosFalsos(),
        procesamientos: ProcesamientosFalsos(),
        publicaciones: publicaciones,
        comentarios: ComentariosFalsos(),
        fotos: FotosFalsas(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> irA(WidgetTester tester, String ruta) async {
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go(ruta);
    await tester.pumpAndSettle();
  }

  Future<void> iniciar(WidgetTester tester) async {
    final campos = find.byType(TextFormField);
    await tester.enterText(campos.first, 'ana@correo.com');
    await tester.enterText(campos.last, 'Clave123!');
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();
  }

  Future<void> llenarRegistro(WidgetTester tester) async {
    final campos = find.byType(TextFormField);
    await tester.enterText(campos.at(0), 'Ana Paz');
    await tester.enterText(campos.at(1), 'ana@correo.com');
    await tester.enterText(campos.at(2), 'ana_p');
    await tester.enterText(campos.at(3), 'Clave123!');
    await tester.enterText(campos.at(4), 'Clave123!');
    await tester.tap(find.text('Crear cuenta').last);
    await tester.pumpAndSettle();
  }

  group('rutas', () {
    testWidgets('sin sesión empieza en login y no deja entrar a Inicio', (
      tester,
    ) async {
      await abrir(tester);
      expect(find.byType(LoginPage), findsOneWidget);
      await irA(tester, Rutas.inicio);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(InicioPage), findsNothing);
      await irA(tester, Rutas.configuracion);
      expect(find.byType(LoginPage), findsOneWidget);
    });

    testWidgets('con sesión guardada empieza en Inicio y sale de login', (
      tester,
    ) async {
      await abrir(tester, conSesion: true);
      expect(find.byType(InicioPage), findsOneWidget);
      await irA(tester, Rutas.login);
      expect(find.byType(InicioPage), findsOneWidget);
      await irA(tester, Rutas.registro);
      expect(find.byType(InicioPage), findsOneWidget);
    });

    testWidgets('al iniciar sesión las rutas llevan a Inicio', (tester) async {
      await abrir(tester);
      await iniciar(tester);
      expect(find.byType(InicioPage), findsOneWidget);
      expect(sesion.ultimoCorreo, 'ana@correo.com');
    });

    testWidgets('cerrar sesión vuelve a login', (tester) async {
      await abrir(tester, conSesion: true);
      await irA(tester, Rutas.configuracion);
      expect(find.byType(ConfiguracionPage), findsOneWidget);
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(sesion.cierres, 1);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(ConfiguracionPage), findsNothing);
    });
  });

  group('avisos de publicaciones nuevas', () {
    testWidgets('los avisos esperan en otra pestaña, y la pastilla aparece al '
        'volver a Inicio', (tester) async {
      await abrir(tester, conSesion: true);
      await tester.tap(find.bySemanticsLabel('Perfil'));
      await tester.pumpAndSettle();
      expect(find.byType(PerfilPage), findsOneWidget);
      publicaciones.emitirNueva('n1');
      publicaciones.emitirNueva('n2');
      await tester.pumpAndSettle();
      expect(find.byType(AvisoPublicacionesNuevas), findsNothing);
      await tester.tap(find.bySemanticsLabel('Inicio'));
      await tester.pumpAndSettle();
      expect(find.text('2 publicaciones nuevas'), findsOneWidget);
    });

    testWidgets('al cerrar la sesión se descartan, y otra sesión empieza sin '
        'avisos', (tester) async {
      await abrir(tester, conSesion: true);
      publicaciones.emitirNueva('n1');
      await tester.pumpAndSettle();
      expect(find.text('1 publicación nueva'), findsOneWidget);
      await irA(tester, Rutas.configuracion);
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      await iniciar(tester);
      expect(find.byType(InicioPage), findsOneWidget);
      expect(find.byType(AvisoPublicacionesNuevas), findsNothing);
    });
  });

  group('login', () {
    testWidgets('el error de credenciales sale bajo la contraseña', (
      tester,
    ) async {
      await abrir(tester);
      sesion.fallo = const FalloSesion(TipoFalloSesion.credencialesIncorrectas);
      final antes = tester.getTopLeft(find.text('Iniciar sesión'));
      await iniciar(tester);
      expect(find.text('Correo o contraseña incorrectos'), findsOneWidget);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(tester.getTopLeft(find.text('Iniciar sesión')), antes);
      // Al cambiar la contraseña, el error desaparece sin salir del campo.
      await tester.enterText(find.byType(TextFormField).last, 'Otra123!');
      await tester.pumpAndSettle();
      expect(find.text('Correo o contraseña incorrectos'), findsNothing);
    });

    testWidgets('el error de credenciales también se va al editar el correo', (
      tester,
    ) async {
      await abrir(tester);
      sesion.fallo = const FalloSesion(TipoFalloSesion.credencialesIncorrectas);
      await iniciar(tester);
      expect(find.text('Correo o contraseña incorrectos'), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField).first,
        'otra@correo.com',
      );
      await tester.pumpAndSettle();
      expect(find.text('Correo o contraseña incorrectos'), findsNothing);
    });

    testWidgets('el error de un campo se corrige mientras se escribe', (
      tester,
    ) async {
      await abrir(tester);
      final correo = find.byType(TextFormField).first;
      // Antes del primer error no se valida mientras se escribe.
      await tester.enterText(correo, 'ana');
      await tester.pumpAndSettle();
      expect(find.text('Escribe un correo válido'), findsNothing);
      // Al salir del campo aparece el error.
      await tester.tap(find.text('Iniciar sesión'));
      await tester.pumpAndSettle();
      expect(find.text('Escribe un correo válido'), findsOneWidget);
      // Con el error visible, cada cambio se vuelve a validar.
      await tester.enterText(correo, 'ana@correo');
      await tester.pumpAndSettle();
      expect(find.text('Escribe un correo válido'), findsOneWidget);
      await tester.enterText(correo, 'ana@correo.com');
      await tester.pumpAndSettle();
      expect(find.text('Escribe un correo válido'), findsNothing);
      // Ya corregido, vuelve a no validarse hasta salir del campo.
      await tester.enterText(correo, 'ana');
      await tester.pumpAndSettle();
      expect(find.text('Escribe un correo válido'), findsNothing);
    });

    testWidgets('sin conexión muestra la alerta y Reintentar repite', (
      tester,
    ) async {
      await abrir(tester);
      sesion.fallo = const FalloSesion(TipoFalloSesion.sinConexion);
      await iniciar(tester);
      expect(find.byType(AppAlerta), findsOneWidget);
      expect(find.text('No hay conexión'), findsOneWidget);
      sesion.fallo = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(sesion.intentos, 2);
      expect(find.byType(InicioPage), findsOneWidget);
    });

    testWidgets('con campos vacíos no se envía nada', (tester) async {
      await abrir(tester);
      await tester.tap(find.text('Iniciar sesión'));
      await tester.pumpAndSettle();
      expect(sesion.intentos, 0);
      expect(find.text('Escribe tu contraseña'), findsOneWidget);
    });
  });

  group('registro', () {
    Future<void> abrirRegistro(WidgetTester tester) async {
      await abrir(tester);
      await tester.tap(find.text('Crear cuenta'));
      await tester.pumpAndSettle();
      expect(find.byType(RegistroPage), findsOneWidget);
    }

    testWidgets('crea la cuenta y entra a Inicio', (tester) async {
      await abrirRegistro(tester);
      await llenarRegistro(tester);
      expect(sesion.ultimoNombre, 'Ana Paz');
      expect(sesion.ultimoUsuario, 'ana_p');
      expect(find.byType(InicioPage), findsOneWidget);
    });

    testWidgets('correo existente se muestra bajo el correo', (tester) async {
      await abrirRegistro(tester);
      sesion.fallo = const FalloSesion(TipoFalloSesion.correoExistente);
      await llenarRegistro(tester);
      expect(find.text('Ese correo ya tiene cuenta'), findsOneWidget);
      expect(find.text('Ese usuario ya existe'), findsNothing);
      expect(find.byType(RegistroPage), findsOneWidget);
    });

    testWidgets('usuario ocupado se muestra bajo el usuario', (tester) async {
      await abrirRegistro(tester);
      sesion.fallo = const FalloSesion(TipoFalloSesion.usuarioOcupado);
      await llenarRegistro(tester);
      expect(find.text('Ese usuario ya existe'), findsOneWidget);
      expect(find.text('Ese correo ya tiene cuenta'), findsNothing);
      expect(find.byType(RegistroPage), findsOneWidget);
    });

    testWidgets('el error del usuario se corrige sin salir del campo', (
      tester,
    ) async {
      await abrirRegistro(tester);
      const mensaje = 'Usa de 3 a 20 letras, números, punto o guion bajo';
      final usuario = find.byType(TextFormField).at(2);
      await tester.enterText(usuario, 'a b');
      await tester.pumpAndSettle();
      expect(find.text(mensaje), findsNothing);
      await tester.tap(find.text('Crear cuenta').last);
      await tester.pumpAndSettle();
      expect(find.text(mensaje), findsOneWidget);
      await tester.enterText(usuario, 'ana_p');
      await tester.pumpAndSettle();
      expect(find.text(mensaje), findsNothing);
    });

    testWidgets('la confirmación se revalida al cambiar la contraseña', (
      tester,
    ) async {
      await abrirRegistro(tester);
      final campos = find.byType(TextFormField);
      await tester.enterText(campos.at(3), 'Clave123!');
      await tester.enterText(campos.at(4), 'Otra123!');
      await tester.tap(find.text('Crear cuenta').last);
      await tester.pumpAndSettle();
      expect(find.text('Las contraseñas no coinciden'), findsOneWidget);
      await tester.enterText(campos.at(3), 'Otra123!');
      await tester.pumpAndSettle();
      expect(find.text('Las contraseñas no coinciden'), findsNothing);
    });

    testWidgets('el usuario ocupado se borra al editar el campo', (
      tester,
    ) async {
      await abrirRegistro(tester);
      sesion.fallo = const FalloSesion(TipoFalloSesion.usuarioOcupado);
      await llenarRegistro(tester);
      expect(find.text('Ese usuario ya existe'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(2), 'ana_p2');
      await tester.pumpAndSettle();
      expect(find.text('Ese usuario ya existe'), findsNothing);
      // Volver al valor rechazado no lo marca de nuevo hasta enviar otra vez.
      await tester.enterText(find.byType(TextFormField).at(2), 'ana_p');
      await tester.pumpAndSettle();
      expect(find.text('Ese usuario ya existe'), findsNothing);
    });

    testWidgets('el correo existente se borra al editar el campo', (
      tester,
    ) async {
      await abrirRegistro(tester);
      sesion.fallo = const FalloSesion(TipoFalloSesion.correoExistente);
      await llenarRegistro(tester);
      expect(find.text('Ese correo ya tiene cuenta'), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'otra@correo.com',
      );
      await tester.pumpAndSettle();
      expect(find.text('Ese correo ya tiene cuenta'), findsNothing);
    });

    testWidgets('sin conexión muestra la alerta', (tester) async {
      await abrirRegistro(tester);
      sesion.fallo = const FalloSesion(TipoFalloSesion.sinConexion);
      await llenarRegistro(tester);
      expect(find.byType(AppAlerta), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.byType(AppAlerta), findsNothing);
      expect(sesion.intentos, 1);
    });
  });
}
