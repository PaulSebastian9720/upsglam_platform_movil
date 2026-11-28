import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/componentes/campo_texto.dart';

void main() {
  group('CampoTexto', () {
    late TextEditingController controlador;
    late TextEditingController otro;
    final formulario = GlobalKey<FormState>();

    String? obligatorio(String? v) => (v ?? '').isEmpty ? 'Falta' : null;

    Future<void> abrir(
      WidgetTester tester, {
      FormFieldValidator<String>? validador,
      Listenable? revalida,
    }) async {
      controlador = TextEditingController();
      otro = TextEditingController();
      addTearDown(controlador.dispose);
      addTearDown(otro.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Form(
              key: formulario,
              child: Column(
                children: [
                  CampoTexto(
                    etiqueta: 'Dato',
                    controlador: controlador,
                    validador: validador ?? obligatorio,
                    revalida: revalida,
                  ),
                  TextField(controller: otro),
                ],
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('tocar fuera quita el foco y no vuelve al cerrar una alerta', (
      tester,
    ) async {
      await abrir(tester);
      await tester.tap(find.byType(TextFormField));
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.hasPrimaryFocus, isTrue);
      // Tocar fuera del campo (en el vacío de la pantalla) quita el foco.
      await tester.tapAt(const Offset(780, 580));
      await tester.pump();
      final editable = tester.state<EditableTextState>(
        find.byType(EditableText).first,
      );
      expect(editable.widget.focusNode.hasFocus, isFalse);
      // Una alerta que se abre y se cierra no devuelve el foco al campo.
      final contexto = tester.element(find.byType(Scaffold));
      final alerta = AppAlerta.mostrar(contexto, TipoAlerta.sinConexion);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      await alerta;
      expect(editable.widget.focusNode.hasFocus, isFalse);
    });

    testWidgets('antes del primer error no valida mientras se escribe', (
      tester,
    ) async {
      await abrir(
        tester,
        validador: (v) => (v ?? '').length < 3 ? 'Corto' : null,
      );
      await tester.enterText(find.byType(TextFormField), 'a');
      await tester.pumpAndSettle();
      expect(find.text('Corto'), findsNothing);
    });

    testWidgets('al salir del campo valida y con el error revalida', (
      tester,
    ) async {
      await abrir(
        tester,
        validador: (v) => (v ?? '').length < 3 ? 'Corto' : null,
      );
      await tester.tap(find.byType(TextFormField));
      await tester.enterText(find.byType(TextFormField), 'a');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField).last);
      await tester.pumpAndSettle();
      expect(find.text('Corto'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'ab');
      await tester.pumpAndSettle();
      expect(find.text('Corto'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'abc');
      await tester.pumpAndSettle();
      expect(find.text('Corto'), findsNothing);
    });

    testWidgets('un error nuevo reemplaza al anterior mientras se escribe', (
      tester,
    ) async {
      String? dos(String? v) {
        final t = v ?? '';
        if (t.isEmpty) return 'Vacío';
        return t.length < 3 ? 'Corto' : null;
      }

      await abrir(tester, validador: dos);
      formulario.currentState!.validate();
      await tester.pumpAndSettle();
      expect(find.text('Vacío'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'a');
      await tester.pumpAndSettle();
      expect(find.text('Corto'), findsOneWidget);
      expect(find.text('Vacío'), findsNothing);
    });
  });

  group('CampoTexto con revalida', () {
    testWidgets('el error se va cuando el otro dato lo corrige', (
      tester,
    ) async {
      final principal = TextEditingController(text: 'abc');
      final otro = TextEditingController(text: 'x');
      addTearDown(principal.dispose);
      addTearDown(otro.dispose);
      final formulario = GlobalKey<FormState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Form(
              key: formulario,
              child: CampoTexto(
                etiqueta: 'Confirmar',
                controlador: principal,
                validador: (v) => v == otro.text ? null : 'No coincide',
                revalida: otro,
              ),
            ),
          ),
        ),
      );
      // Sin error, el cambio del otro dato no muestra nada.
      otro.text = 'y';
      await tester.pumpAndSettle();
      expect(find.text('No coincide'), findsNothing);
      formulario.currentState!.validate();
      await tester.pumpAndSettle();
      expect(find.text('No coincide'), findsOneWidget);
      otro.text = 'abc';
      await tester.pumpAndSettle();
      expect(find.text('No coincide'), findsNothing);
    });
  });

  group('AppAlerta', () {
    testWidgets('con vista previa la muestra en lugar del icono', (
      tester,
    ) async {
      bool? resultado;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => resultado = await AppAlerta.mostrar(
                context,
                TipoAlerta.usarFotoPerfil,
                vistaPrevia: const SizedBox(key: Key('vista')),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vista')), findsOneWidget);
      expect(find.text('¿Usar esta foto de perfil?'), findsOneWidget);
      await tester.tap(find.text('Usar foto'));
      await tester.pumpAndSettle();
      expect(resultado, isTrue);
    });
  });
}
