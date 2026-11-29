import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:upsglam_movil/app.dart';
import 'package:upsglam_movil/config/entorno.dart';
import 'package:upsglam_movil/config/politica_trafico.dart';
import 'package:upsglam_movil/config/restriccion_http.dart';
import 'package:upsglam_movil/repositorios/comentarios_repositorio.dart';
import 'package:upsglam_movil/repositorios/perfil_repositorio.dart';
import 'package:upsglam_movil/repositorios/preferencias_repositorio.dart';
import 'package:upsglam_movil/repositorios/procesamiento_repositorio.dart';
import 'package:upsglam_movil/repositorios/publicaciones_repositorio.dart';
import 'package:upsglam_movil/repositorios/seguidos_repositorio.dart';
import 'package:upsglam_movil/repositorios/sesion_repositorio.dart';
import 'package:upsglam_movil/servicios/api/api_service.dart';
import 'package:upsglam_movil/servicios/descarga_service.dart';
import 'package:upsglam_movil/servicios/eventos_service.dart';
import 'package:upsglam_movil/servicios/galeria_service.dart';
import 'package:upsglam_movil/servicios/preferencias_service.dart';
import 'package:upsglam_movil/servicios/sesion/sesion_service.dart';
import 'package:upsglam_movil/tema/tema_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final faltantes = Entorno.faltantes;
  if (faltantes.isNotEmpty) {
    throw StateError(
      'Faltan variables al compilar con --dart-define: ${faltantes.join(', ')}',
    );
  }
  // En la compilación de publicación, `http` solo se permite hacia el host de
  // API_URL. Se instala antes de crear cualquier cliente de red.
  if (kReleaseMode) {
    HttpOverrides.global = RestriccionHttp(PoliticaTrafico(Entorno.apiUrl));
  }
  // Todas las pantallas están diseñadas en vertical.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // El tema guardado se lee antes, para no mostrar uno y cambiar al otro.
  final tema = TemaController(PreferenciasRepositorio(PreferenciasService()));
  await tema.cargar();
  // La sesión guardada se recupera y renueva antes de elegir la primera
  // pantalla.
  final sesion = await SesionService.iniciar();
  final api = ApiService(sesion);
  // Los eventos en tiempo real se reciben mientras hay sesión: la conexión se
  // abre al entrar y se cierra al salir.
  final eventos = EventosService(api, sesion)..vincular();
  final publicaciones = PublicacionesRepositorio(api, eventos: eventos);
  final seguidos = SeguidosRepositorio(api, sesion);
  runApp(
    UpsGlamApp(
      sesion: SesionRepositorio(sesion, api),
      perfiles: PerfilRepositorio(
        api,
        sesion,
        cambiosPublicaciones: publicaciones.cambios,
        cambiosSeguimiento: seguidos.cambios,
      ),
      seguidos: seguidos,
      procesamientos: ProcesamientoRepositorio(
        api,
        DescargaService(),
        GaleriaService(),
      ),
      publicaciones: publicaciones,
      comentarios: ComentariosRepositorio(api, eventos: eventos),
      tema: tema,
    ),
  );
}
