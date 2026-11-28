import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';

/// Baja a un archivo temporal una imagen del servidor de archivos, por la
/// dirección firmada que entrega el backend. Esas direcciones ya llevan su
/// permiso: no se envía el token.
class DescargaService {
  DescargaService({
    http.Client? cliente,
    this.espera = const Duration(seconds: 30),
  }) : _cliente = cliente ?? http.Client();

  final http.Client _cliente;

  /// Tiempo máximo de espera de cada descarga.
  final Duration espera;

  /// Descarga [url] a un archivo temporal llamado [nombre] con la
  /// [extension] dada y devuelve su ruta; quien lo pide debe borrarlo con
  /// [borrar]. Lanza [FalloApi] si no hay conexión o el servidor no la
  /// entrega.
  Future<String> aArchivo(
    String url, {
    required String extension,
    String nombre = 'foto',
  }) async {
    final http.Response respuesta;
    try {
      respuesta = await _cliente.get(Uri.parse(url)).timeout(espera);
    } on TimeoutException {
      throw const FalloApi(alerta: TipoAlerta.sinConexion);
    } on SocketException {
      throw const FalloApi(alerta: TipoAlerta.sinConexion);
    } on http.ClientException {
      throw const FalloApi(alerta: TipoAlerta.sinConexion);
    }
    if (respuesta.statusCode != 200 || respuesta.bodyBytes.isEmpty) {
      throw FalloApi(estado: respuesta.statusCode);
    }
    final carpeta = await Directory.systemTemp.createTemp('upsglam_');
    final archivo = File('${carpeta.path}/$nombre.$extension');
    await archivo.writeAsBytes(respuesta.bodyBytes, flush: true);
    return archivo.path;
  }

  /// Borra un archivo descargado y su carpeta temporal.
  Future<void> borrar(String ruta) async {
    try {
      await File(ruta).parent.delete(recursive: true);
    } on FileSystemException {
      // Ya no estaba.
    }
  }
}
