import 'package:flutter/material.dart';

import 'package:upsglam_movil/tema/app_theme.dart';
import 'package:upsglam_movil/componentes/app_icono.dart';

/// Campo con etiqueta flotante: el nombre va dentro de la caja y sube al
/// borde al tocarla o al tener texto. Antes del primer error se valida al
/// salir; con un error visible se vuelve a validar con cada cambio, de modo que
/// desaparece en cuanto el valor es correcto. La línea del error está siempre
/// reservada, para que nada se mueva cuando aparece.
class CampoTexto extends StatefulWidget {
  const CampoTexto({
    super.key,
    required this.etiqueta,
    required this.controlador,
    this.pista,
    this.validador,
    this.teclado,
    this.accion = TextInputAction.next,
    this.autocompletar,
    this.esClave = false,
    this.alEnviar,
    this.lineas = 1,
    this.foco,
    this.soloLectura = false,
    this.revalida,
  });

  final String etiqueta;
  final TextEditingController controlador;
  final String? pista;
  final FormFieldValidator<String>? validador;
  final TextInputType? teclado;
  final TextInputAction accion;
  final Iterable<String>? autocompletar;
  final bool esClave;
  final VoidCallback? alEnviar;

  /// Más de una para textos largos, como la descripción. El campo crece hacia
  /// abajo y la línea del error sigue reservada debajo.
  final int lineas;
  final FocusNode? foco;

  /// Se ve, se puede copiar, pero no se puede cambiar.
  final bool soloLectura;

  /// Otro dato del que depende el validador, como la contraseña respecto de
  /// su confirmación: si cambia mientras este campo muestra un error, se
  /// vuelve a validar.
  final Listenable? revalida;

  @override
  State<CampoTexto> createState() => _CampoTextoState();
}

class _CampoTextoState extends State<CampoTexto> {
  late bool _oculta = widget.esClave;
  final _campo = GlobalKey<FormFieldState<String>>();

  @override
  void initState() {
    super.initState();
    widget.revalida?.addListener(_revalidar);
  }

  @override
  void didUpdateWidget(CampoTexto anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.revalida != widget.revalida) {
      anterior.revalida?.removeListener(_revalidar);
      widget.revalida?.addListener(_revalidar);
    }
  }

  @override
  void dispose() {
    widget.revalida?.removeListener(_revalidar);
    super.dispose();
  }

  /// Solo un campo que ya muestra un error se valida mientras se escribe.
  void _revalidar() {
    final campo = _campo.currentState;
    if (campo != null && campo.hasError) campo.validate();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    // El teclado se dibuja sobre la página: se deja ese margen para que el
    // campo activo siempre quede visible.
    final teclado = MediaQuery.viewInsetsOf(context).bottom;
    return TextFormField(
      key: _campo,
      controller: widget.controlador,
      focusNode: widget.foco,
      readOnly: widget.soloLectura,
      minLines: widget.lineas,
      maxLines: widget.lineas,
      validator: widget.validador,
      // Se ejecuta después de que el campo toma el valor nuevo.
      onChanged: (_) => _revalidar(),
      autovalidateMode: AutovalidateMode.onUnfocus,
      keyboardType:
          widget.teclado ??
          (widget.lineas > 1 ? TextInputType.multiline : null),
      textInputAction: widget.accion,
      autofillHints: widget.autocompletar,
      obscureText: _oculta,
      autocorrect: widget.lineas > 1,
      enableSuggestions: !widget.esClave,
      style: widget.soloLectura
          ? tema.textTheme.bodyLarge?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            )
          : tema.textTheme.bodyLarge,
      scrollPadding: EdgeInsets.all(
        AppEspacio.l,
      ).copyWith(bottom: teclado + AppEspacio.xl),
      // Se quita el foco del campo activo y no del ámbito: así el campo que la
      // persona dejó no recupera el foco ni el teclado al cerrarse una alerta.
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      onFieldSubmitted: (_) => widget.alEnviar?.call(),
      decoration: InputDecoration(
        labelText: widget.etiqueta,
        // En textos largos la etiqueta empieza arriba, no al centro.
        alignLabelWithHint: widget.lineas > 1,
        hintText: widget.pista,
        helperText: ' ',
        suffixIcon: widget.esClave
            ? IconButton(
                tooltip: _oculta ? 'Mostrar contraseña' : 'Ocultar contraseña',
                onPressed: () => setState(() => _oculta = !_oculta),
                icon: AppIcono(
                  _oculta ? Iconos.verClave : Iconos.ocultarClave,
                  color: tema.colorScheme.onSurfaceVariant,
                ),
              )
            : null,
      ),
    );
  }
}
