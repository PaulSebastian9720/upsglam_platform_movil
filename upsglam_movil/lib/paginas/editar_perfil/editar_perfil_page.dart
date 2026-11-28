import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/componentes/avatar_usuario.dart';
import 'package:upsglam_movil/componentes/boton_principal.dart';
import 'package:upsglam_movil/componentes/campo_texto.dart';
import 'package:upsglam_movil/componentes/encabezado_pagina.dart';
import 'package:upsglam_movil/componentes/estado_vacio.dart';
import 'package:upsglam_movil/modelos/perfil.dart';
import 'package:upsglam_movil/tema/app_theme.dart';
import 'package:upsglam_movil/utilidades/validadores.dart';
import 'package:upsglam_movil/paginas/editar_perfil/componentes/cambiar_foto.dart';
import 'package:upsglam_movil/paginas/editar_perfil/componentes/formulario_carga.dart';
import 'package:upsglam_movil/paginas/editar_perfil/editar_perfil_controller.dart';

class EditarPerfilPage extends StatelessWidget {
  const EditarPerfilPage({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => EditarPerfilController(context.read(), context.read()),
    child: const _EditarPerfilVista(),
  );
}

class _EditarPerfilVista extends StatelessWidget {
  const _EditarPerfilVista();

  @override
  Widget build(BuildContext context) {
    final controlador = context.watch<EditarPerfilController>();
    final perfil = controlador.perfil;
    final Widget contenido;
    if (perfil != null) {
      contenido = _Formulario(perfil: perfil);
    } else if (controlador.fallo) {
      contenido = EstadoVacio(
        mensaje: 'No pudimos cargar tu perfil',
        accion: 'Reintentar',
        alPulsar: controlador.cargar,
      );
    } else {
      contenido = const SingleChildScrollView(
        padding: EdgeInsets.all(AppEspacio.base),
        child: FormularioCarga(),
      );
    }
    return Scaffold(
      // El teclado tapa la parte de abajo y la página se desplaza.
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppEspacio.base,
                AppEspacio.base,
                AppEspacio.base,
                0,
              ),
              child: EncabezadoPagina(titulo: 'Editar perfil'),
            ),
            Expanded(child: contenido),
          ],
        ),
      ),
    );
  }
}

class _Formulario extends StatefulWidget {
  const _Formulario({required this.perfil});

  final Perfil perfil;

  @override
  State<_Formulario> createState() => _FormularioState();
}

class _FormularioState extends State<_Formulario> {
  final _formulario = GlobalKey<FormState>();
  late final _nombre = TextEditingController(text: widget.perfil.nombre);
  // Usuario y correo solo se muestran: no se pueden cambiar.
  late final _usuario = TextEditingController(text: widget.perfil.usuario);
  late final _correo = TextEditingController(text: widget.perfil.correo ?? '');
  late final _descripcion = TextEditingController(
    text: widget.perfil.descripcion,
  );
  final _focoNombre = FocusNode();
  final _focoDescripcion = FocusNode();

  /// El último nombre y la última descripción que el servidor no aceptó.
  String? _nombreRechazado;
  String? _descripcionRechazada;

  String? _validarNombre(String? valor) =>
      Validadores.nombre(valor) ??
      (valor == _nombreRechazado ? Validadores.datoRechazado : null);

  String? _validarDescripcion(String? valor) =>
      Validadores.descripcion(valor) ??
      (valor == _descripcionRechazada ? Validadores.datoRechazado : null);

  @override
  void initState() {
    super.initState();
    // Un rechazo del servidor se olvida en cuanto se edita su campo.
    _nombre.addListener(() {
      if (_nombreRechazado != null && _nombre.text != _nombreRechazado) {
        _nombreRechazado = null;
      }
    });
    _descripcion.addListener(() {
      if (_descripcionRechazada != null &&
          _descripcion.text != _descripcionRechazada) {
        _descripcionRechazada = null;
      }
    });
  }

  @override
  void dispose() {
    _nombre.dispose();
    _usuario.dispose();
    _correo.dispose();
    _descripcion.dispose();
    _focoNombre.dispose();
    _focoDescripcion.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final controlador = context.read<EditarPerfilController>();
    if (controlador.guardando) return;
    FocusScope.of(context).unfocus();
    if (!_formulario.currentState!.validate()) {
      final primero = Validadores.nombre(_nombre.text) != null
          ? _focoNombre
          : _focoDescripcion;
      primero.requestFocus();
      return;
    }
    final resultado = await controlador.guardar(
      nombre: _nombre.text,
      descripcion: _descripcion.text,
    );
    if (!mounted) return;
    switch (resultado) {
      case ResultadoGuardado.guardado:
        context.pop();
      case ResultadoGuardado.nombreRechazado:
        // El error aparece bajo el campo, sin mover nada.
        _nombreRechazado = _nombre.text;
        _formulario.currentState!.validate();
        _focoNombre.requestFocus();
      case ResultadoGuardado.descripcionRechazada:
        _descripcionRechazada = _descripcion.text;
        _formulario.currentState!.validate();
        _focoDescripcion.requestFocus();
      case ResultadoGuardado.sinConexion:
        final otra = await AppAlerta.mostrar(context, TipoAlerta.sinConexion);
        if (otra && mounted) await _guardar();
      case ResultadoGuardado.fallo:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudieron guardar los cambios')),
        );
      case null:
        break;
    }
  }

  /// Elige la foto, la muestra recortada en círculo y solo con "Usar foto" la
  /// sube; las alertas piden otra foto o reintentar.
  Future<void> _cambiarFoto() async {
    final controlador = context.read<EditarPerfilController>();
    final resultado = await controlador.elegirFoto();
    if (!mounted) return;
    switch (resultado) {
      case ResultadoFoto.elegida:
        final foto = controlador.fotoElegida!;
        final usar = await AppAlerta.mostrar(
          context,
          TipoAlerta.usarFotoPerfil,
          vistaPrevia: AvatarUsuario(
            imagen: foto.ruta,
            usuario: widget.perfil.usuario,
            tamano: AppMedida.avatarEditar,
          ),
        );
        if (!mounted) {
          // La pantalla se cerró con la vista previa abierta: la copia
          // temporal no debe quedar.
          await controlador.descartarPendiente();
          return;
        }
        if (usar) {
          await _subirFoto();
        } else {
          await controlador.descartarPendiente();
        }
      case ResultadoFoto.archivoNoValido:
        await _pedirOtra(TipoAlerta.archivoNoValido);
      case ResultadoFoto.fallo:
        _avisarFallo();
      case ResultadoFoto.fotoMuyGrande ||
          ResultadoFoto.sinConexion ||
          ResultadoFoto.cambiada ||
          ResultadoFoto.cancelada ||
          null:
        break;
    }
  }

  /// Sube la foto confirmada; sin conexión se ofrece repetir el envío.
  Future<void> _subirFoto() async {
    final controlador = context.read<EditarPerfilController>();
    final resultado = await controlador.subirFoto();
    if (!mounted) return;
    switch (resultado) {
      case ResultadoFoto.archivoNoValido:
        await _pedirOtra(TipoAlerta.archivoNoValido);
      case ResultadoFoto.fotoMuyGrande:
        await _pedirOtra(TipoAlerta.fotoMuyGrande);
      case ResultadoFoto.sinConexion:
        final otra = await AppAlerta.mostrar(context, TipoAlerta.sinConexion);
        if (otra && mounted) {
          await _subirFoto();
        } else {
          await controlador.descartarPendiente();
        }
      case ResultadoFoto.fallo:
        _avisarFallo();
      case ResultadoFoto.elegida ||
          ResultadoFoto.cambiada ||
          ResultadoFoto.cancelada ||
          null:
        break;
    }
  }

  Future<void> _pedirOtra(TipoAlerta alerta) async {
    if (await AppAlerta.mostrar(context, alerta) && mounted) {
      await _cambiarFoto();
    }
  }

  void _avisarFallo() => ScaffoldMessenger.of(
    context,
  ).showSnackBar(const SnackBar(content: Text('No se pudo cambiar la foto')));

  @override
  Widget build(BuildContext context) {
    final controlador = context.watch<EditarPerfilController>();
    final perfil = controlador.perfil ?? widget.perfil;
    return LayoutBuilder(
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
                    CambiarFoto(
                      imagen: perfil.avatar,
                      usuario: perfil.usuario,
                      alPulsar:
                          controlador.guardando || controlador.subiendoFoto
                          ? null
                          : _cambiarFoto,
                    ),
                    const SizedBox(height: AppEspacio.l),
                    CampoTexto(
                      etiqueta: 'Nombre completo',
                      pista: 'Cómo te llamas',
                      controlador: _nombre,
                      foco: _focoNombre,
                      validador: _validarNombre,
                      autocompletar: const [AutofillHints.name],
                    ),
                    const SizedBox(height: AppEspacio.s),
                    CampoTexto(
                      etiqueta: 'Usuario',
                      controlador: _usuario,
                      soloLectura: true,
                    ),
                    const SizedBox(height: AppEspacio.s),
                    CampoTexto(
                      etiqueta: 'Correo',
                      controlador: _correo,
                      soloLectura: true,
                    ),
                    const SizedBox(height: AppEspacio.s),
                    CampoTexto(
                      etiqueta: 'Descripción',
                      pista: 'Cuéntale a la gente quién eres',
                      controlador: _descripcion,
                      foco: _focoDescripcion,
                      validador: _validarDescripcion,
                      lineas: 4,
                      accion: TextInputAction.newline,
                    ),
                    const Spacer(),
                    const SizedBox(height: AppEspacio.base),
                    BotonPrincipal(
                      texto: 'Guardar cambios',
                      cargando: controlador.guardando,
                      alPulsar: _guardar,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
