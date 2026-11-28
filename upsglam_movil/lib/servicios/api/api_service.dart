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

  Future<Object?> _enviar(
    String metodo,
    String ruta, {
    Map<String, String>? consulta,
    Object? cuerpo,
    bool autenticada = true,
  }) async {
    var respuesta = await _intentar(
      metodo,
      ruta,
      consulta,
      cuerpo,
      autenticada,
    );
    if (respuesta.statusCode == 401 && autenticada) {
      final renovada = await _sesion.renovar();
      if (renovada) {
        respuesta = await _intentar(
          metodo,
          ruta,
          consulta,
          cuerpo,
          autenticada,
        );
      }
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
    String metodo,
    String ruta,
    Map<String, String>? consulta,
    Object? cuerpo,
    bool autenticada,
  ) async {
    final peticion = http.Request(
      metodo,
      Uri.parse('$_urlBase$ruta').replace(queryParameters: consulta),
    )..headers['Accept'] = 'application/json';
    if (cuerpo != null) {
      peticion.headers['Content-Type'] = 'application/json; charset=utf-8';
      peticion.body = jsonEncode(cuerpo);
    }
    if (autenticada) {
      final token = await _sesion.token();
      if (token != null) peticion.headers['Authorization'] = 'Bearer $token';
    }
    try {
      final flujo = await _cliente.send(peticion).timeout(espera);
      return await http.Response.fromStream(flujo).timeout(espera);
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
