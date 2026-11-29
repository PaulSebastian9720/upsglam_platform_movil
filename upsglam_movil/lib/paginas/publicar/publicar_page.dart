import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/componentes/boton_principal.dart';
import 'package:upsglam_movil/componentes/campo_texto.dart';
import 'package:upsglam_movil/componentes/encabezado_pagina.dart';
import 'package:upsglam_movil/componentes/imagen_app.dart';
import 'package:upsglam_movil/componentes/visor_imagen.dart';
import 'package:upsglam_movil/modelos/filtro.dart';
import 'package:upsglam_movil/modelos/foto.dart';
import 'package:upsglam_movil/modelos/resultado_publicar.dart';
import 'package:upsglam_movil/paginas/publicar/publicar_controller.dart';
import 'package:upsglam_movil/rutas/rutas.dart';
import 'package:upsglam_movil/tema/app_theme.dart';
import 'package:upsglam_movil/utilidades/validadores.dart';

/// Nueva publicación: la foto con su filtro y un texto.
class PublicarPage extends StatelessWidget {
  const PublicarPage({super.key, required this.foto});

  final Foto foto;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => PublicarController(context.read(), foto),
    child: const _PublicarVista(),
  );
}

class _PublicarVista extends StatefulWidget {
  const _PublicarVista();

  @override
  State<_PublicarVista> createState() => _PublicarVistaState();
}

class _PublicarVistaState extends State<_PublicarVista> {
  final _formulario = GlobalKey<FormState>();
  final _texto = TextEditingController();
  bool _confirmando = false;

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> _publicar() async {
    if (_confirmando) return;
    FocusScope.of(context).unfocus();
    if (!_formulario.currentState!.validate()) return;
    // Publicar es visible para los demás: se confirma antes de enviar.
    _confirmando = true;
    final confirmada = await AppAlerta.mostrar(
      context,
      TipoAlerta.publicarFoto,
    );
    _confirmando = false;
    if (!confirmada || !mounted) return;
    await _enviar();
  }

  /// Envía la publicación. Sin conexión se ofrece reintentar con la misma
  /// foto y el mismo texto.
  Future<void> _enviar() async {
    final resultado = await context.read<PublicarController>().publicar(
      _texto.text,
    );
    if (!mounted || resultado == null) return;
    switch (resultado) {
      case ResultadoPublicar.publicada:
        // Cierra cámara, edición y esta pantalla: la publicación ya está en
        // Inicio y en tu perfil.
        context.go(Rutas.inicio);
      case ResultadoPublicar.sinConexion:
        if (await AppAlerta.mostrar(context, TipoAlerta.sinConexion) &&
            mounted) {
          await _enviar();
        }
      case ResultadoPublicar.yaPublicada:
        _avisar('Esta foto ya está publicada');
      case ResultadoPublicar.fallo:
        _avisar('No se pudo publicar');
    }
  }

  void _avisar(String mensaje) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(mensaje)));

  @override
  Widget build(BuildContext context) {
    final control = context.watch<PublicarController>();
    final foto = control.foto;
    final descripcion = foto.filtro == Filtro.original
        ? 'Tu foto'
        : 'Tu foto con ${foto.filtro.nombre}';
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, limites) => SingleChildScrollView(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: limites.maxHeight),
              child: IntrinsicHeight(
                child: Padding(
                  padding: const EdgeInsets.all(AppEspacio.base),
                  child: Form(
                    key: _formulario,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const EncabezadoPagina(titulo: 'Nueva publicación'),
                        const SizedBox(height: AppEspacio.l),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Tocar la foto la abre a pantalla completa.
                            Semantics(
                              button: true,
                              label: 'Ampliar foto',
                              child: GestureDetector(
                                onTap: () => VisorImagen.abrir(
                                  context,
                                  ruta: foto.ruta,
                                  descripcion: descripcion,
                                ),
                                child: SizedBox(
                                  width: AppMedida.miniaturaPublicarAncho,
                                  height: AppMedida.miniaturaPublicarAlto,
                                  child: ImagenApp.recurso(
                                    foto.ruta,
                                    descripcion: descripcion,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppEspacio.m),
                            Expanded(
                              child: CampoTexto(
                                etiqueta: 'Escribe algo sobre tu foto',
                                controlador: _texto,
                                validador: Validadores.textoPublicacion,
                                lineas: 7,
                                accion: TextInputAction.newline,
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        const SizedBox(height: AppEspacio.base),
                        BotonPrincipal(
                          texto: 'Publicar',
                          cargando: control.publicando,
                          alPulsar: _publicar,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
