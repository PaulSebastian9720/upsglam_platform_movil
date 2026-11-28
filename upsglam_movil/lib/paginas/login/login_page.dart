import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/componentes/boton_principal.dart';
import 'package:upsglam_movil/componentes/campo_texto.dart';
import 'package:upsglam_movil/rutas/rutas.dart';
import 'package:upsglam_movil/tema/app_theme.dart';
import 'package:upsglam_movil/utilidades/validadores.dart';
import 'package:upsglam_movil/componentes/portada_acceso.dart';
import 'package:upsglam_movil/paginas/login/login_controller.dart';

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => LoginController(context.read()),
    child: const _LoginVista(),
  );
}

class _LoginVista extends StatefulWidget {
  const _LoginVista();

  @override
  State<_LoginVista> createState() => _LoginVistaState();
}

class _LoginVistaState extends State<_LoginVista> {
  final _formulario = GlobalKey<FormState>();
  final _correo = TextEditingController();
  final _clave = TextEditingController();

  /// El último par de correo y contraseña que el servidor rechazó.
  String? _rechazado;

  String _par() => '${_correo.text.trim().toLowerCase()}\n${_clave.text}';

  @override
  void initState() {
    super.initState();
    // El rechazo se olvida en cuanto se edita el correo o la contraseña.
    _correo.addListener(_olvidarRechazo);
    _clave.addListener(_olvidarRechazo);
  }

  void _olvidarRechazo() {
    if (_rechazado != null && _par() != _rechazado) _rechazado = null;
  }

  String? _validarClave(String? valor) =>
      Validadores.claveObligatoria(valor) ??
      (_rechazado != null && _par() == _rechazado
          ? Validadores.credencialesIncorrectas
          : null);

  @override
  void dispose() {
    _correo.dispose();
    _clave.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    FocusScope.of(context).unfocus();
    if (!_formulario.currentState!.validate()) return;
    final resultado = await context.read<LoginController>().entrar(
      correo: _correo.text,
      clave: _clave.text,
    );
    if (!mounted) return;
    switch (resultado) {
      case ResultadoLogin.entro:
        break; // las rutas llevan a Inicio al abrirse la sesión
      case ResultadoLogin.credencialesIncorrectas:
        // El error aparece bajo la contraseña, sin mover nada.
        _rechazado = _par();
        _formulario.currentState!.validate();
      case ResultadoLogin.sinConexion:
        final otra = await AppAlerta.mostrar(context, TipoAlerta.sinConexion);
        if (otra && mounted) await _entrar();
      case ResultadoLogin.fallo:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo iniciar sesión')),
        );
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cargando = context.watch<LoginController>().cargando;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        // El teclado tapa la parte de abajo en vez de empujar los botones.
        resizeToAvoidBottomInset: false,
        body: LayoutBuilder(
          builder: (context, limites) => SingleChildScrollView(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: limites.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const PortadaAcceso(),
                    Expanded(
                      child: SafeArea(
                        top: false,
                        minimum: const EdgeInsets.all(AppEspacio.base),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Inicia sesión',
                              style: tema.textTheme.headlineLarge,
                            ),
                            const SizedBox(height: AppEspacio.l),
                            AutofillGroup(
                              child: Form(
                                key: _formulario,
                                child: Column(
                                  children: [
                                    CampoTexto(
                                      etiqueta: 'Correo',
                                      pista: 'nombre@correo.com',
                                      controlador: _correo,
                                      validador: Validadores.correo,
                                      teclado: TextInputType.emailAddress,
                                      autocompletar: const [
                                        AutofillHints.email,
                                      ],
                                    ),
                                    const SizedBox(height: AppEspacio.s),
                                    CampoTexto(
                                      etiqueta: 'Contraseña',
                                      pista: 'Tu contraseña',
                                      controlador: _clave,
                                      validador: _validarClave,
                                      // El error de credenciales depende
                                      // también del correo.
                                      revalida: _correo,
                                      esClave: true,
                                      accion: TextInputAction.done,
                                      autocompletar: const [
                                        AutofillHints.password,
                                      ],
                                      alEnviar: _entrar,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: AppEspacio.s),
                            BotonPrincipal(
                              texto: 'Iniciar sesión',
                              cargando: cargando,
                              alPulsar: _entrar,
                            ),
                            const Spacer(),
                            const SizedBox(height: AppEspacio.l),
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '¿Aún no tienes cuenta?',
                                  style: tema.textTheme.bodyLarge?.copyWith(
                                    color: tema.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => context.push(Rutas.registro),
                                  child: const Text('Crear cuenta'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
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
