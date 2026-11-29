import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:upsglam_movil/app.dart';
import 'package:upsglam_movil/config/entorno.dart';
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
  runApp(
    UpsGlamApp(
      sesion: SesionRepositorio(sesion, api),
      perfiles: PerfilRepositorio(api, sesion),
      seguidos: SeguidosRepositorio(api, sesion),
      procesamientos: ProcesamientoRepositorio(
        api,
        DescargaService(),
        GaleriaService(),
      ),
      publicaciones: PublicacionesRepositorio(api, eventos: eventos),
      comentarios: ComentariosRepositorio(api, eventos: eventos),
      tema: tema,
    ),
  );
}
