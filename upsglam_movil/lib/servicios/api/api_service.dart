import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'package:upsglam_movil/componentes/app_alerta.dart';
import 'package:upsglam_movil/config/entorno.dart';
import 'package:upsglam_movil/modelos/fallo_api.dart';
import 'package:upsglam_movil/servicios/sesion/sesion_service.dart';

/// Único cliente del backend. Es el único que envía el token (`Authorization:
/// Bearer`) y el único que convierte las respuestas de error en [FalloApi].
///
/// Ante un 401 renueva la sesión una vez y repite la petición una vez; si
/// vuelve a fallar, cierra la sesión y las rutas llevan a `/login`.
class ApiService {
  ApiService(
    this._sesion, {
    http.Client? cliente,
    String? urlBase,
    this.espera = const Duration(seconds: 20),
  }) : _cliente = cliente ?? http.Client(),
       _urlBase = urlBase ?? Entorno.apiUrl;

  final SesionService _sesion;
  final http.Client _cliente;
  final String _urlBase;

  /// Tiempo máximo de espera de cada petición.
  final Duration espera;

  /// Las rutas con `autenticada: false` son las públicas del backend y no
  /// llevan token.
  Future<Object?> get(
    String ruta, {
    Map<String, String>? consulta,
    bool autenticada = true,
  }) => _enviar('GET', ruta, consulta: consulta, autenticada: autenticada);

  Future<Object?> post(String ruta, {Object? cuerpo}) =>
      _enviar('POST', ruta, cuerpo: cuerpo);

  Future<Object?> put(String ruta, {Object? cuerpo}) =>
      _enviar('PUT', ruta, cuerpo: cuerpo);

  Future<Object?> patch(String ruta, {Object? cuerpo}) =>
      _enviar('PATCH', ruta, cuerpo: cuerpo);

  Future<Object?> delete(String ruta) => _enviar('DELETE', ruta);

  /// Sube un archivo como `multipart/form-data` en la parte [campo], junto
  /// con las partes de texto de [campos]. El tipo real lo decide el backend
  /// por los bytes del archivo, no por su nombre. Espera más que las demás
  /// peticiones porque el archivo puede pesar MB y el servidor puede tardar
  /// en procesarlo.
  Future<Object?> subir(
    String metodo,
    String ruta, {
    required String campo,
    required String archivo,
    Map<String, String> campos = const {},
  }) => _ejecutar(
    () async => http.MultipartRequest(metodo, _uri(ruta, null))
      ..fields.addAll(campos)
      ..files.add(await http.MultipartFile.fromPath(campo, archivo)),
    autenticada: true,
    espera: espera * 3,
  );

  /// Envía solo partes de texto como `multipart/form-data`, sin ningún
  /// archivo: es el formulario de las rutas que aceptan una foto o la
  /// referencia a una ya subida.
  Future<Object?> formulario(
    String metodo,
    String ruta, {
    required Map<String, String> campos,
  }) => _ejecutar(
    () async =>
        http.MultipartRequest(metodo, _uri(ruta, null))..fields.addAll(campos),
    autenticada: true,
  );

  /// Abre un flujo `text/event-stream` (SSE) y devuelve sus líneas, que
  /// siguen llegando hasta que el servidor o la red lo cierran, o hasta que
  /// quien escucha cancela. Solo se espera la respuesta inicial: el flujo no
  /// tiene tiempo máximo, porque no hay un fin previsto.
  ///
  /// Como en las demás rutas, un 401 renueva la sesión una vez y repite la
  /// petición una vez; si vuelve a fallar, cierra la sesión.
  Future<Stream<String>> abrirEventos(String ruta) async {
    var respuesta = await _abrirFlujo(ruta);
    if (respuesta.statusCode == 401) {
      await respuesta.stream.drain<void>();
      final renovada = await _sesion.renovar();
      if (renovada) respuesta = await _abrirFlujo(ruta);
      if (!renovada || respuesta.statusCode == 401) {
        await _sesion.cerrarSesion();
        throw const FalloApi(estado: 401, codigo: 'no_autenticado');
      }
    }
    if (respuesta.statusCode < 200 || respuesta.statusCode >= 300) {
      throw _convertir(
        await _conRed(() => http.Response.fromStream(respuesta)),
      );
    }
    return respuesta.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());
  }

  Future<http.StreamedResponse> _abrirFlujo(String ruta) async {
    final peticion = http.Request('GET', _uri(ruta, null))
      ..headers['Accept'] = 'text/event-stream';
    final token = await _sesion.token();
    if (token != null) peticion.headers['Authorization'] = 'Bearer $token';
    return _conRed(() => _cliente.send(peticion));
  }

  /// Convierte los fallos de la red en [FalloApi] sin conexión, y también la
  /// espera agotada.
  Future<T> _conRed<T>(Future<T> Function() operacion) async {
    try {
      return await operacion().timeout(espera);
    } on TimeoutException {
      throw const FalloApi(alerta: TipoAlerta.sinConexion);
    } on SocketException {
      throw const FalloApi(alerta: TipoAlerta.sinConexion);
    } on http.ClientException {
      throw const FalloApi(alerta: TipoAlerta.sinConexion);
    }
  }

  Uri _uri(String ruta, Map<String, String>? consulta) =>
      Uri.parse('$_urlBase$ruta').replace(queryParameters: consulta);

  Future<Object?> _enviar(
    String metodo,
    String ruta, {
    Map<String, String>? consulta,
    Object? cuerpo,
    bool autenticada = true,
  }) => _ejecutar(() async {
    final peticion = http.Request(metodo, _uri(ruta, consulta));
    if (cuerpo != null) {
      peticion.headers['Content-Type'] = 'application/json; charset=utf-8';
      peticion.body = jsonEncode(cuerpo);
    }
    return peticion;
  }, autenticada: autenticada);

  /// Una petición ya enviada no se puede repetir, por eso se recibe cómo
  /// crearla: así el reintento tras renovar el token arma una nueva.
  Future<Object?> _ejecutar(
    Future<http.BaseRequest> Function() crear, {
    required bool autenticada,
    Duration? espera,
  }) async {
    final limite = espera ?? this.espera;
    var respuesta = await _intentar(crear, autenticada, limite);
    if (respuesta.statusCode == 401 && autenticada) {
      final renovada = await _sesion.renovar();
      if (renovada) respuesta = await _intentar(crear, autenticada, limite);
      if (!renovada || respuesta.statusCode == 401) {
        await _sesion.cerrarSesion();
        throw const FalloApi(estado: 401, codigo: 'no_autenticado');
      }
    }
    if (respuesta.statusCode >= 200 && respuesta.statusCode < 300) {
      return respuesta.bodyBytes.isEmpty
          ? null
          : jsonDecode(utf8.decode(respuesta.bodyBytes));
    }
    throw _convertir(respuesta);
  }

  Future<http.Response> _intentar(
    Future<http.BaseRequest> Function() crear,
    bool autenticada,
    Duration limite,
  ) async {
    final peticion = await crear()
      ..headers['Accept'] = 'application/json';
    if (autenticada) {
      final token = await _sesion.token();
      if (token != null) peticion.headers['Authorization'] = 'Bearer $token';
    }
    try {
      final flujo = await _cliente.send(peticion).timeout(limite);
      return await http.Response.fromStream(flujo).timeout(limite);
    } on TimeoutException {
      throw const FalloApi(alerta: TipoAlerta.sinConexion);
    } on SocketException {
      throw const FalloApi(alerta: TipoAlerta.sinConexion);
    } on http.ClientException {
      throw const FalloApi(alerta: TipoAlerta.sinConexion);
    }
  }

  /// La alerta sale del código HTTP, nunca del texto del error. Los 400 y 422
  /// con `campo` se muestran bajo ese campo.
  FalloApi _convertir(http.Response respuesta) {
    String? codigo;
    String? campo;
    try {
      final cuerpo = jsonDecode(utf8.decode(respuesta.bodyBytes));
      if (cuerpo is Map) {
        codigo = cuerpo['codigo'] as String?;
        campo = cuerpo['campo'] as String?;
      }
    } on FormatException {
      // Un cuerpo que no es JSON solo deja sin código ni campo.
    }
    final estado = respuesta.statusCode;
    return FalloApi(
      estado: estado,
      codigo: codigo,
      campo: estado == 400 || estado == 422 ? campo : null,
      alerta: switch (estado) {
        413 => TipoAlerta.fotoMuyGrande,
        415 => TipoAlerta.archivoNoValido,
        429 => TipoAlerta.servidorOcupado,
        503 => TipoAlerta.filtrosNoDisponibles,
        _ => null,
      },
    );
  }
}
