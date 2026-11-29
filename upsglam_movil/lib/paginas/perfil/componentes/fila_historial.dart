import 'package:flutter/material.dart';

import 'package:upsglam_movil/componentes/app_icono.dart';
import 'package:upsglam_movil/componentes/imagen_app.dart';
import 'package:upsglam_movil/modelos/foto_historial.dart';
import 'package:upsglam_movil/modelos/procesamiento.dart';
import 'package:upsglam_movil/tema/app_theme.dart';
import 'package:upsglam_movil/utilidades/formatos.dart';

/// Una foto del historial: el original, una flecha y sus resultados
/// superpuestos en línea recta; a la derecha, cuántos filtros lleva y cuándo
/// se aplicó el último.
class FilaHistorial extends StatelessWidget {
  const FilaHistorial({super.key, required this.foto, required this.alPulsar});

  final FotoHistorial foto;
  final VoidCallback alPulsar;

  /// Resultados que se apilan a la vista; el resto solo cuenta en el total.
  static const maximoApilados = 4;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final total = foto.procesamientos.length;
    final cuenta = total == 1 ? '1 filtro' : '$total filtros';
    final apilados = foto.procesamientos.take(maximoApilados).toList();
    return Semantics(
      button: true,
      label: '$cuenta, ${Formatos.hace(foto.creado)}',
      excludeSemantics: true,
      child: InkWell(
        onTap: alPulsar,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppEspacio.base,
            vertical: AppEspacio.s,
          ),
          child: Row(
            children: [
              _Miniatura(child: _original(tema)),
              const SizedBox(width: AppEspacio.s),
              AppIcono(Iconos.flecha, color: tema.colorScheme.onSurfaceVariant),
              const SizedBox(width: AppEspacio.s),
              SizedBox(
                width:
                    AppMedida.miniatura +
                    AppMedida.apilado * (apilados.length - 1),
                height: AppMedida.miniatura,
                child: Stack(
                  children: [
                    for (var i = 0; i < apilados.length; i++)
                      Positioned(
                        left: AppMedida.apilado * i,
                        child: _Apilado(child: _resultado(tema, apilados[i])),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppEspacio.s),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      cuenta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tema.textTheme.titleMedium,
                    ),
                    Text(
                      Formatos.hace(foto.creado),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tema.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// La foto original; si no llegó al servidor, un bloque gris.
  Widget _original(ThemeData tema) {
    final original = foto.original;
    if (original == null) {
      return ColoredBox(color: tema.colorScheme.surfaceContainerHighest);
    }
    return ImagenApp.recurso(
      original,
      clave: foto.originalClave,
      descripcion: 'Original',
    );
  }

  Widget _resultado(ThemeData tema, Procesamiento p) {
    final estados = tema.extension<AppEstados>()!;
    final resultado = p.resultado;
    if (p.estado == EstadoProcesamiento.lista && resultado != null) {
      return ImagenApp.recurso(
        resultado,
        clave: p.resultadoClave,
        descripcion: p.nivel == null
            ? p.filtro.nombre
            : '${p.filtro.nombre} · ${p.nivel!.nombre}',
      );
    }
    return ColoredBox(
      color: tema.colorScheme.surfaceContainerHighest,
      child: Center(
        child: p.estado == EstadoProcesamiento.fallo
            ? AppIcono(Iconos.alerta, color: estados.fallo)
            : SizedBox.square(
                dimension: AppMedida.icono,
                child: CircularProgressIndicator(
                  strokeWidth: AppMedida.bordeRueda,
                  backgroundColor: tema.colorScheme.outline,
                ),
              ),
      ),
    );
  }
}

class _Miniatura extends StatelessWidget {
  const _Miniatura({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      SizedBox.square(dimension: AppMedida.miniatura, child: child);
}

/// Un resultado apilado: lleva un aro del color del fondo que lo separa del
/// que tiene debajo.
class _Apilado extends StatelessWidget {
  const _Apilado({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: BoxDecoration(
      border: Border.all(
        color: Theme.of(context).scaffoldBackgroundColor,
        width: AppMedida.aroApilado,
      ),
    ),
    child: SizedBox.square(dimension: AppMedida.miniatura, child: child),
  );
}
