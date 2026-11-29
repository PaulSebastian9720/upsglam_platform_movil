import 'package:flutter/material.dart';

import 'package:upsglam_movil/modelos/metricas_gpu.dart';
import 'package:upsglam_movil/modelos/procesamiento.dart';
import 'package:upsglam_movil/tema/app_theme.dart';
import 'package:upsglam_movil/utilidades/formatos.dart';

/// La ficha técnica de un filtro, con estilo de consola: las vistas que se
/// deslizan después de la foto.
///
/// Las cajas de datos se reparten en vistas según el alto real que tiene cada
/// una. Cada caja se mide con las medidas de [AppConsola] (línea, relleno,
/// borde y separación) y nunca se parte entre dos vistas: si no cabe en la
/// vista que se está llenando, pasa a la siguiente. Las cajas de GPU
/// («n/m · GPU») y las de tiempos («n/m · TIEMPOS») van en vistas distintas.
/// Si toda la ficha cabe en una vista, es una sola y sin numeración, como la
/// de un filtro que falló y no tiene cifras.
abstract final class FichaConsola {
  /// Las vistas de la ficha de [p] para un área de [area]: al menos una.
  static List<Widget> vistas(BuildContext context, Procesamiento p, Size area) {
    final escala = MediaQuery.textScalerOf(context);
    final ancho =
        area.width -
        2 * AppConsola.margen -
        2 * AppConsola.bordeCaja -
        AppConsola.relleno.horizontal;
    final medidor = _Medidor(escala, ancho);
    final franja = medidor.alto(
      'FICHA',
      _estiloFranja(),
      ancho: double.infinity,
    );
    final disponible =
        area.height -
        AppConsola.margen -
        AppConsola.margenAbajo -
        AppConsola.rellenoFranja.vertical -
        franja -
        AppConsola.separacion;

    final titulo = 'FICHA TÉCNICA · ${p.filtro.nombre.toUpperCase()}';
    final m = p.metricas;
    final gpu = <_Caja>[
      _laFoto(p),
      _parametros(p),
      if (m != null && m.hayDatos) ...[_reparto(m), _kernels(m)],
    ];
    final tiempos = <_Caja>[
      if (m != null && m.hayDatos && m.hayTiempos) ...[
        _tiemposGpu(m),
        _tiemposServicio(m),
        _totalApi(m),
      ],
    ];

    final altosGpu = [for (final c in gpu) c.alto(medidor)];
    final altosTiempos = [for (final c in tiempos) c.alto(medidor)];
    final todo = [...altosGpu, ...altosTiempos];
    if (cabenEnUna(todo, disponible)) {
      return [
        _Consola(titulo: titulo, cajas: [...gpu, ...tiempos]),
      ];
    }
    final vistasGpu = repartir(altosGpu, disponible);
    final vistasTiempos = repartir(altosTiempos, disponible);
    final total = vistasGpu.length + vistasTiempos.length;
    var n = 0;
    List<Widget> armar(
      List<List<int>> reparto,
      List<_Caja> cajas,
      String parte,
    ) => [
      for (final indices in reparto)
        _Consola(
          titulo: titulo,
          marca: '${++n}/$total · $parte',
          cajas: [for (final i in indices) cajas[i]],
        ),
    ];
    return [
      ...armar(vistasGpu, gpu, 'GPU'),
      ...armar(vistasTiempos, tiempos, 'TIEMPOS'),
    ];
  }

  /// Alto de [altos] puestos uno bajo otro con la separación entre cajas.
  static double _suma(Iterable<double> altos) {
    var total = 0.0;
    var n = 0;
    for (final a in altos) {
      total += a;
      n++;
    }
    return total + (n > 1 ? (n - 1) * AppConsola.separacion : 0);
  }

  /// Todas las cajas caben en una vista de alto [disponible].
  static bool cabenEnUna(List<double> altos, double disponible) =>
      _suma(altos) <= disponible;

  /// Reparte cajas de [altos] en vistas de alto [disponible], sin partir
  /// ninguna: una caja que no cabe junto a las anteriores abre una vista
  /// nueva. Una caja más alta que la vista entera queda sola en la suya. La
  /// respuesta son los índices de las cajas de cada vista.
  static List<List<int>> repartir(List<double> altos, double disponible) {
    final vistas = <List<int>>[];
    var actual = <int>[];
    var usado = 0.0;
    for (var i = 0; i < altos.length; i++) {
      final con = actual.isEmpty
          ? altos[i]
          : usado + AppConsola.separacion + altos[i];
      if (actual.isNotEmpty && con > disponible) {
        vistas.add(actual);
        actual = [];
        usado = 0;
      }
      usado = actual.isEmpty
          ? altos[i]
          : usado + AppConsola.separacion + altos[i];
      actual.add(i);
    }
    if (actual.isNotEmpty) vistas.add(actual);
    return vistas;
  }
}

TextStyle _estiloFranja() => AppConsola.estilo(
  color: AppPaleta.oscura.fondo,
  tam: AppConsola.tamanoFranja,
  alto: AppConsola.altoFranja,
  peso: FontWeight.w700,
);

/// Mide textos con la escala de letra del teléfono. [ancho] es el ancho
/// interior de una caja.
class _Medidor {
  const _Medidor(this.escala, this.ancho);

  final TextScaler escala;
  final double ancho;

  TextPainter _pintor(String texto, TextStyle estilo, double maximo) {
    return TextPainter(
      text: TextSpan(text: texto, style: estilo),
      textDirection: TextDirection.ltr,
      textScaler: escala,
    )..layout(maxWidth: maximo < 0 ? 0 : maximo);
  }

  /// Alto del texto con [ancho] disponible, o con el ancho dado.
  double alto(String texto, TextStyle estilo, {double? ancho, int? lineas}) {
    final pintor = _pintor(texto, estilo, ancho ?? this.ancho);
    var alto = pintor.height;
    if (lineas != null) {
      final una = pintor.preferredLineHeight;
      if (alto > una * lineas) alto = una * lineas;
    }
    pintor.dispose();
    return alto;
  }

  /// Ancho natural del texto en una sola línea, sin pasar de [ancho].
  double natural(String texto, TextStyle estilo) {
    final pintor = _pintor(texto, estilo, double.infinity);
    final natural = pintor.maxIntrinsicWidth;
    pintor.dispose();
    return natural < ancho ? natural : ancho;
  }
}

/// Fondo oscuro con líneas de barrido, franja amarilla y las cajas de datos.
class _Consola extends StatelessWidget {
  const _Consola({required this.titulo, required this.cajas, this.marca});

  final String titulo;
  final String? marca;
  final List<_Caja> cajas;

  @override
  Widget build(BuildContext context) {
    final franja = _estiloFranja();
    return CustomPaint(
      painter: const _Barrido(),
      child: SizedBox.expand(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppConsola.margen,
            AppConsola.margen,
            AppConsola.margen,
            AppConsola.margenAbajo,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: AppConsola.destaque,
                padding: AppConsola.rellenoFranja,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        titulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: franja,
                      ),
                    ),
                    if (marca != null) ...[
                      const SizedBox(width: AppEspacio.s),
                      Text(marca!, style: franja),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppConsola.separacion),
              // Las cajas ya se repartieron para que quepan; el desplazamiento
              // solo respalda a una caja más alta que la vista entera.
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < cajas.length; i++) ...[
                        if (i > 0)
                          const SizedBox(height: AppConsola.separacion),
                        cajas[i].construir(),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fondo de la consola: color liso con una línea fina cada pocos píxeles.
class _Barrido extends CustomPainter {
  const _Barrido();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppConsola.fondo);
    final linea = Paint()..color = AppConsola.barrido;
    for (var y = size.height - 1; y >= 0; y -= AppConsola.barridoAlto) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), linea);
    }
  }

  @override
  bool shouldRepaint(_Barrido anterior) => false;
}

/// Una caja con borde azul, un título amarillo y sus filas. Sabe cuánto mide
/// y cómo dibujarse, con las mismas medidas.
class _Caja {
  const _Caja(this.titulo, this.filas);

  final String titulo;
  final List<_Fila> filas;

  static TextStyle get _estiloTitulo => AppConsola.estilo(
    color: AppConsola.destaque,
    tam: AppConsola.tamanoSeccion,
    alto: AppConsola.altoSeccion,
  );

  double alto(_Medidor m) {
    var total =
        2 * AppConsola.bordeCaja +
        AppConsola.relleno.vertical +
        m.alto(titulo, _estiloTitulo) +
        AppConsola.separacionTitulo;
    for (final f in filas) {
      total += f.alto(m);
    }
    return total + (filas.length - 1) * AppConsola.separacionFilas;
  }

  Widget construir() => Container(
    key: ValueKey('caja:$titulo'),
    padding: AppConsola.relleno,
    decoration: BoxDecoration(
      border: Border.all(color: AppConsola.borde, width: AppConsola.bordeCaja),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppConsola.separacionTitulo),
          child: Text(titulo, style: _estiloTitulo),
        ),
        for (var i = 0; i < filas.length; i++) ...[
          if (i > 0) const SizedBox(height: AppConsola.separacionFilas),
          filas[i].construir(),
        ],
      ],
    ),
  );
}

/// Una fila de una caja, con su alto calculado por la misma regla con la que
/// se dibuja.
abstract class _Fila {
  const _Fila();

  double alto(_Medidor m);

  Widget construir();
}

const _sinDato = '—';

String _num(int? n) => n == null ? _sinDato : Formatos.entero(n);

/// Etiqueta a la izquierda y valor a la derecha.
class _Dato extends _Fila {
  const _Dato(this.etiqueta, this.valor, {this.color});

  final String etiqueta;
  final String valor;
  final Color? color;

  TextStyle get _estiloEtiqueta =>
      AppConsola.estilo(color: AppConsola.etiqueta);

  @override
  double alto(_Medidor m) {
    final anchoEtiqueta = m.natural(etiqueta, _estiloEtiqueta);
    final resto = m.ancho - anchoEtiqueta - AppEspacio.s;
    final a = m.alto(etiqueta, _estiloEtiqueta);
    final v = m.alto(valor, AppConsola.estilo(color: color), ancho: resto);
    return a > v ? a : v;
  }

  @override
  Widget construir() => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(etiqueta, style: _estiloEtiqueta),
      const SizedBox(width: AppEspacio.s),
      Flexible(
        child: Text(
          valor,
          textAlign: TextAlign.right,
          style: AppConsola.estilo(color: color),
        ),
      ),
    ],
  );
}

/// Un texto suelto en una caja.
class _Texto extends _Fila {
  const _Texto(this.texto);

  final String texto;

  @override
  double alto(_Medidor m) => m.alto(texto, AppConsola.estilo());

  @override
  Widget construir() => Text(texto, style: AppConsola.estilo());
}

/// Una medida con su barra de bloques: llena la parte que le toca del total.
class _Medida extends _Fila {
  const _Medida({
    required this.etiqueta,
    required this.ms,
    required this.total,
    required this.color,
  });

  final String etiqueta;
  final double ms;
  final double total;
  final Color color;

  String get _valor => '${Formatos.ms(ms)} ms';

  TextStyle get _estiloEtiqueta =>
      AppConsola.estilo(color: AppConsola.etiqueta);

  @override
  double alto(_Medidor m) {
    final anchoValor = m.natural(_valor, AppConsola.estilo());
    final resto = m.ancho - anchoValor - AppEspacio.s;
    final a = m.alto(etiqueta, _estiloEtiqueta, ancho: resto, lineas: 1);
    final v = m.alto(_valor, AppConsola.estilo());
    return (a > v ? a : v) +
        AppConsola.separacionTitulo +
        AppConsola.bloqueAlto;
  }

  @override
  Widget construir() {
    final llenos = bloquesLlenos(ms, total);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                etiqueta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _estiloEtiqueta,
              ),
            ),
            const SizedBox(width: AppEspacio.s),
            Text(_valor, style: AppConsola.estilo()),
          ],
        ),
        const SizedBox(height: AppConsola.separacionTitulo),
        ExcludeSemantics(
          child: Row(
            children: [
              for (var i = 0; i < AppConsola.bloquesBarra; i++) ...[
                if (i > 0) const SizedBox(width: AppConsola.bloqueSeparacion),
                SizedBox(
                  width: AppConsola.bloqueAncho,
                  height: AppConsola.bloqueAlto,
                  child: ColoredBox(
                    color: i < llenos ? color : AppConsola.vacio,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Bloques que se llenan de una barra de [AppConsola.bloquesBarra]: la parte
/// que [ms] ocupa de [total], y al menos uno si hubo algún tiempo.
int bloquesLlenos(double ms, double total) {
  if (ms <= 0 || total <= 0) return 0;
  final n = (ms / total * AppConsola.bloquesBarra).round();
  return n.clamp(1, AppConsola.bloquesBarra);
}

/// La tabla de kernels y, debajo, su total.
class _TablaKernels extends _Fila {
  const _TablaKernels(this.m);

  final MetricasGpu m;

  static const _encabezado = ['#', 'Kernel', 'Bloque', 'Grid', 'ms'];

  /// Los textos de cada fila de la tabla, encabezado incluido.
  List<List<String>> get _filas => [
    _encabezado,
    for (final k in m.kernels)
      [
        '${k.orden}',
        k.kernel,
        '${k.bloque.$1}×${k.bloque.$2}',
        '${k.grid.$1}×${k.grid.$2}',
        Formatos.ms(k.ms),
      ],
  ];

  EdgeInsets get _relleno => const EdgeInsets.symmetric(
    vertical: AppConsola.separacionTitulo,
  ).copyWith(right: AppEspacio.s);

  _Dato get _total => _Dato(
    'Total kernels',
    m.msKernel == null ? _sinDato : '${Formatos.ms(m.msKernel!)} ms',
    color: AppConsola.destaque,
  );

  @override
  double alto(_Medidor medidor) {
    final filas = _filas;
    final estilo = AppConsola.estilo();
    // Las columnas de ancho propio miden lo que su texto más largo; la del
    // nombre se lleva el resto y el nombre se parte en renglones si no cabe.
    final anchos = List<double>.filled(5, 0);
    for (final fila in filas) {
      for (final c in const [0, 2, 3, 4]) {
        final w = medidor.natural(fila[c], estilo) + _relleno.horizontal;
        if (w > anchos[c]) anchos[c] = w;
      }
    }
    final fijo = anchos.fold<double>(0, (a, b) => a + b);
    final nombre = medidor.ancho - fijo;
    var total = 0.0;
    for (final fila in filas) {
      var alto = 0.0;
      for (var c = 0; c < 5; c++) {
        final a = medidor.alto(
          fila[c],
          estilo,
          ancho: c == 1 ? nombre - _relleno.horizontal : anchos[c],
        );
        if (a > alto) alto = a;
      }
      total += alto + _relleno.vertical;
    }
    return total + AppConsola.separacionFilas + _total.alto(medidor);
  }

  @override
  Widget construir() {
    final cabecera = AppConsola.estilo(color: AppConsola.etiqueta);
    final celda = AppConsola.estilo();
    Widget texto(String t, TextStyle estilo) => Padding(
      padding: _relleno,
      child: Text(t, style: estilo),
    );
    final filas = _filas;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Table(
          columnWidths: const {
            0: IntrinsicColumnWidth(),
            1: FlexColumnWidth(),
            2: IntrinsicColumnWidth(),
            3: IntrinsicColumnWidth(),
            4: IntrinsicColumnWidth(),
          },
          children: [
            for (var i = 0; i < filas.length; i++)
              TableRow(
                children: [
                  for (final t in filas[i]) texto(t, i == 0 ? cabecera : celda),
                ],
              ),
          ],
        ),
        const SizedBox(height: AppConsola.separacionFilas),
        _total.construir(),
      ],
    );
  }
}

_Caja _laFoto(Procesamiento p) {
  final m = p.metricas;
  final (estado, color) = switch (p.estado) {
    EstadoProcesamiento.lista => ('LISTA', AppConsola.bien),
    EstadoProcesamiento.aplicando => ('APLICANDO', AppConsola.etiqueta),
    EstadoProcesamiento.fallo => ('FALLÓ', AppConsola.mal),
  };
  final solicitud = m?.gpuSolicitudId;
  return _Caja('LA FOTO', [
    _Dato('Filtro', p.filtro.nombre),
    _Dato(
      'Tamaño',
      m?.ancho == null || m?.alto == null
          ? _sinDato
          : '${m!.ancho} × ${m.alto} px',
    ),
    _Dato('Píxeles', _num(m?.pixeles)),
    _Dato('Estado', estado, color: color),
    _Dato(
      'Solicitud',
      solicitud == null
          ? _sinDato
          : '${solicitud.length < 8 ? solicitud : solicitud.substring(0, 8)}…',
    ),
  ]);
}

_Caja _parametros(Procesamiento p) {
  final nivel = p.nivel;
  return _Caja('PARÁMETROS', [
    if (nivel != null) _Dato('Nivel', nivel.nombre, color: AppConsola.destaque),
    for (final e in p.parametros.entries)
      _Dato(e.key, Formatos.parametro(e.value)),
    if (nivel == null && p.parametros.isEmpty) const _Texto('Sin parámetros'),
  ]);
}

_Caja _reparto(MetricasGpu m) {
  final k = m.kernels.first;
  return _Caja('REPARTO', [
    _Dato(
      'Bloque',
      '${k.bloque.$1} × ${k.bloque.$2} · '
          '${Formatos.entero(k.hilosPorBloque)} hilos',
    ),
    _Dato(
      'Grid',
      '${k.grid.$1} × ${k.grid.$2} · ${Formatos.entero(k.bloques)} bloques',
    ),
    _Dato('Hilos por kernel', _num(m.hilosPorKernel)),
    _Dato('Hilos sin píxel', _num(m.hilosSinPixel)),
    _Dato('Hilos lanzados', _num(m.hilosLanzados), color: AppConsola.destaque),
  ]);
}

_Caja _kernels(MetricasGpu m) =>
    _Caja('KERNELS · ${m.kernels.length}', [_TablaKernels(m)]);

_Caja _tiemposGpu(MetricasGpu m) {
  final total = m.tiemposServicio!.gpu;
  return _Caja('GPU · ${Formatos.ms(total)} ms', [
    _Medida(
      etiqueta: 'Host → Device',
      ms: m.msCpuGpu!,
      total: total,
      color: AppConsola.etiqueta,
    ),
    _Medida(
      etiqueta: 'Kernels',
      ms: m.msKernel!,
      total: total,
      color: AppConsola.destaque,
    ),
    _Medida(
      etiqueta: 'Device → Host',
      ms: m.msGpuCpu!,
      total: total,
      color: AppConsola.etiqueta,
    ),
    // No se mide: es lo que queda de la GPU al restar lo demás.
    _Medida(
      etiqueta: 'CPU del filtro',
      ms: m.msCpuFiltro!,
      total: total,
      color: AppConsola.calculado,
    ),
  ]);
}

_Caja _tiemposServicio(MetricasGpu m) {
  final t = m.tiemposServicio!;
  return _Caja('SERVICIO · ${Formatos.ms(t.total)} ms', [
    _Medida(
      etiqueta: 'Decodificación',
      ms: t.decodificacion,
      total: t.total,
      color: AppConsola.etiqueta,
    ),
    _Medida(
      etiqueta: 'Cola',
      ms: t.cola,
      total: t.total,
      color: AppConsola.etiqueta,
    ),
    _Medida(
      etiqueta: 'GPU',
      ms: t.gpu,
      total: t.total,
      color: AppConsola.destaque,
    ),
    _Medida(
      etiqueta: 'Codificación',
      ms: t.codificacion,
      total: t.total,
      color: AppConsola.etiqueta,
    ),
  ]);
}

_Caja _totalApi(MetricasGpu m) {
  final total = m.msTotalApi!;
  return _Caja('TOTAL API · ${Formatos.ms(total)} ms', [
    _Medida(
      etiqueta: 'Servicio de filtros',
      ms: m.tiemposServicio!.total,
      total: total,
      color: AppConsola.destaque,
    ),
    _Medida(
      etiqueta: 'Storage, base y red',
      ms: m.msFueraDelServicio!,
      total: total,
      color: AppConsola.etiqueta,
    ),
  ]);
}
