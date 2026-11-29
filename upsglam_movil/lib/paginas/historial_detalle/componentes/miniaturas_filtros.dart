import 'package:flutter/material.dart';

import 'package:upsglam_movil/componentes/app_icono.dart';
import 'package:upsglam_movil/componentes/imagen_app.dart';
import 'package:upsglam_movil/modelos/procesamiento.dart';
import 'package:upsglam_movil/tema/app_theme.dart';

/// Los filtros de la foto como miniaturas cuadradas: primero la original y
/// luego cada filtro con su resultado, con el nombre y, debajo y más pequeña,
/// la variante usada. Dos variantes del mismo filtro son dos miniaturas.
class MiniaturasFiltros extends StatelessWidget {
  const MiniaturasFiltros({
    super.key,
    required this.original,
    required this.claveOriginal,
    required this.procesamientos,
    required this.elegido,
    required this.viendoOriginal,
    required this.alElegir,
    required this.alElegirOriginal,
  });

  final String? original;
  final String? claveOriginal;
  final List<Procesamiento> procesamientos;

  /// Id del filtro elegido.
  final String? elegido;
  final bool viendoOriginal;
  final ValueChanged<Procesamiento> alElegir;
  final VoidCallback alElegirOriginal;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Miniatura(
          nombre: 'Original',
          seleccionada: viendoOriginal,
          alPulsar: alElegirOriginal,
          imagen: original == null
              ? null
              : ImagenApp.recurso(
                  original!,
                  clave: claveOriginal,
                  descripcion: 'Original',
                ),
        ),
        for (final p in procesamientos) ...[
          _Miniatura(
            nombre: p.filtro.nombre,
            variante: p.nivel?.nombre,
            seleccionada: !viendoOriginal && p.id == elegido,
            alPulsar: () => alElegir(p),
            estado: p.estado,
            imagen: p.estado == EstadoProcesamiento.lista && p.resultado != null
                ? ImagenApp.recurso(
                    p.resultado!,
                    clave: p.resultadoClave,
                    descripcion: p.nivel == null
                        ? p.filtro.nombre
                        : '${p.filtro.nombre} · ${p.nivel!.nombre}',
                  )
                : null,
          ),
        ],
      ],
    ),
  );
}

class _Miniatura extends StatelessWidget {
  const _Miniatura({
    required this.nombre,
    required this.seleccionada,
    required this.alPulsar,
    required this.imagen,
    this.variante,
    this.estado = EstadoProcesamiento.lista,
  });

  final String nombre;
  final String? variante;
  final bool seleccionada;
  final VoidCallback alPulsar;
  final Widget? imagen;
  final EstadoProcesamiento estado;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final color = seleccionada ? tema.colorScheme.primary : null;
    final estados = tema.extension<AppEstados>()!;
    const lado = AppMedida.miniaturaFiltro;
    // Los nombres largos (Laplaciano) necesitan más ancho que la miniatura.
    const ancho = AppMedida.miniaturaFiltro + AppEspacio.m;
    return Semantics(
      button: true,
      selected: seleccionada,
      label: variante == null ? nombre : '$nombre, $variante',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: alPulsar,
        child: SizedBox(
          width: ancho,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: lado,
                height: lado,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: color ?? tema.scaffoldBackgroundColor,
                    width: AppMedida.bordeMiniatura,
                  ),
                ),
                child:
                    imagen ??
                    ColoredBox(
                      color: tema.colorScheme.surfaceContainerHighest,
                      child: Center(
                        child: estado == EstadoProcesamiento.fallo
                            ? AppIcono(Iconos.alerta, color: estados.fallo)
                            : estado == EstadoProcesamiento.aplicando
                            ? SizedBox.square(
                                dimension: AppMedida.icono,
                                child: CircularProgressIndicator(
                                  strokeWidth: AppMedida.bordeRueda,
                                  backgroundColor: tema.colorScheme.outline,
                                ),
                              )
                            : null,
                      ),
                    ),
              ),
              const SizedBox(height: AppEspacio.xs),
              Text(
                nombre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tema.textTheme.labelSmall?.copyWith(color: color),
              ),
              if (variante != null)
                Text(
                  variante!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tema.textTheme.bodySmall?.copyWith(color: color),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
