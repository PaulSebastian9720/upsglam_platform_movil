/// Un kernel lanzado en la GPU, tal como lo registra el servicio de filtros.
class KernelGpu {
  const KernelGpu({
    required this.orden,
    required this.kernel,
    required this.bloque,
    required this.grid,
    required this.hilos,
    required this.ms,
  });

  final int orden;
  final String kernel;

  /// Hilos por bloque en x e y.
  final (int, int) bloque;

  /// Bloques de la rejilla en x e y.
  final (int, int) grid;

  /// Hilos que lanzó: bloque por grid.
  final int hilos;
  final double ms;

  int get hilosPorBloque => bloque.$1 * bloque.$2;
  int get bloques => grid.$1 * grid.$2;

  factory KernelGpu.deJson(Object? datos) {
    if (datos is! Map<String, dynamic>) {
      throw const FormatException('El kernel no es un objeto');
    }
    final orden = datos['orden'];
    final kernel = datos['kernel'];
    final hilos = datos['hilos'];
    final ms = datos['ms'];
    if (orden is! int || kernel is! String || hilos is! int || ms is! num) {
      throw const FormatException('El kernel está incompleto');
    }
    return KernelGpu(
      orden: orden,
      kernel: kernel,
      bloque: _par(datos['bloque']),
      grid: _par(datos['grid']),
      hilos: hilos,
      ms: ms.toDouble(),
    );
  }

  static (int, int) _par(Object? valor) {
    if (valor is List && valor.length == 2) {
      final x = valor[0];
      final y = valor[1];
      if (x is int && y is int) return (x, y);
    }
    throw const FormatException('El kernel trae un par de medidas inválido');
  }
}

/// Tiempos del servicio de filtros, en milisegundos.
class TiemposServicio {
  const TiemposServicio({
    required this.decodificacion,
    required this.cola,
    required this.gpu,
    required this.codificacion,
    required this.total,
  });

  final double decodificacion;
  final double cola;
  final double gpu;
  final double codificacion;
  final double total;

  factory TiemposServicio.deJson(Map<String, dynamic> datos) {
    double? numero(String campo) {
      final valor = datos[campo];
      return valor is num ? valor.toDouble() : null;
    }

    final decodificacion = numero('decodificacion');
    final cola = numero('cola');
    final gpu = numero('gpu');
    final codificacion = numero('codificacion');
    final total = numero('total');
    if (decodificacion == null ||
        cola == null ||
        gpu == null ||
        codificacion == null ||
        total == null) {
      throw const FormatException('Los tiempos del servicio están incompletos');
    }
    return TiemposServicio(
      decodificacion: decodificacion,
      cola: cola,
      gpu: gpu,
      codificacion: codificacion,
      total: total,
    );
  }
}

/// Ficha técnica de GPU de un procesamiento propio (`metricas` de
/// `GET /procesamientos/{id}/foto`). Si el procesamiento falló antes de
/// lanzar kernels, o sigue aplicándose, los números son nulos y [kernels]
/// está vacía.
class MetricasGpu {
  const MetricasGpu({
    this.gpuSolicitudId,
    this.ancho,
    this.alto,
    this.hilosLanzados,
    this.msKernel,
    this.msCpuGpu,
    this.msGpuCpu,
    this.msTotalServicio,
    this.msTotalApi,
    this.tiemposServicio,
    this.kernels = const [],
  });

  final String? gpuSolicitudId;
  final int? ancho;
  final int? alto;
  final int? hilosLanzados;
  final double? msKernel;

  /// Host → Device.
  final double? msCpuGpu;

  /// Device → Host.
  final double? msGpuCpu;
  final double? msTotalServicio;
  final double? msTotalApi;
  final TiemposServicio? tiemposServicio;
  final List<KernelGpu> kernels;

  /// Hay cifras que mostrar: el procesamiento llegó a lanzar kernels.
  bool get hayDatos => kernels.isNotEmpty && ancho != null && alto != null;

  /// Están todos los tiempos que usa la vista de tiempos.
  bool get hayTiempos =>
      tiemposServicio != null &&
      msKernel != null &&
      msCpuGpu != null &&
      msGpuCpu != null &&
      msTotalApi != null;

  int? get pixeles => ancho != null && alto != null ? ancho! * alto! : null;

  /// Hilos de un solo kernel, tomando el primero: todos usan la misma rejilla.
  int? get hilosPorKernel => kernels.isEmpty ? null : kernels.first.hilos;

  /// Hilos de la rejilla que no caen sobre ningún píxel.
  int? get hilosSinPixel {
    final por = hilosPorKernel;
    final px = pixeles;
    return por == null || px == null ? null : por - px;
  }

  /// Tiempo del filtro en la CPU, dentro del paso por la GPU: lo que queda del
  /// tiempo de GPU del servicio al restar los kernels y las dos copias.
  double? get msCpuFiltro {
    final gpu = tiemposServicio?.gpu;
    final kernel = msKernel;
    final ida = msCpuGpu;
    final vuelta = msGpuCpu;
    if (gpu == null || kernel == null || ida == null || vuelta == null) {
      return null;
    }
    final resto = gpu - kernel - ida - vuelta;
    return resto < 0 ? 0 : resto;
  }

  /// Lo que la API gasta fuera del servicio de filtros: Storage, base y red.
  double? get msFueraDelServicio {
    final api = msTotalApi;
    final servicio = tiemposServicio?.total;
    if (api == null || servicio == null) return null;
    final resto = api - servicio;
    return resto < 0 ? 0 : resto;
  }

  factory MetricasGpu.deJson(Object? datos) {
    if (datos is! Map<String, dynamic>) {
      throw const FormatException('Las métricas no son un objeto');
    }
    double? numero(String campo) {
      final valor = datos[campo];
      return valor is num ? valor.toDouble() : null;
    }

    int? entero(String campo) {
      final valor = datos[campo];
      return valor is num ? valor.toInt() : null;
    }

    final tiempos = datos['tiemposServicio'];
    final kernels = datos['kernels'];
    final solicitud = datos['gpuSolicitudId'];
    return MetricasGpu(
      gpuSolicitudId: solicitud is String ? solicitud : null,
      ancho: entero('ancho'),
      alto: entero('alto'),
      hilosLanzados: entero('hilosLanzados'),
      msKernel: numero('msKernel'),
      msCpuGpu: numero('msCpuGpu'),
      msGpuCpu: numero('msGpuCpu'),
      msTotalServicio: numero('msTotalServicio'),
      msTotalApi: numero('msTotalApi'),
      tiemposServicio: tiempos is Map<String, dynamic>
          ? TiemposServicio.deJson(tiempos)
          : null,
      kernels: kernels is List
          ? [for (final k in kernels) KernelGpu.deJson(k)]
          : const [],
    );
  }
}
