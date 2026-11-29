import 'dart:io';

import 'package:upsglam_movil/config/politica_trafico.dart';

/// Aplica una [PoliticaTrafico] a todos los clientes HTTP de la aplicación.
///
/// `dart:io` no consulta la configuración de seguridad de red de Android, de
/// modo que la restricción se impone aquí: cada conexión `http` hacia un host
/// no permitido se rechaza con un error antes de abrir el socket. Se instala
/// una sola vez, al arrancar, con `HttpOverrides.global`.
class RestriccionHttp extends HttpOverrides {
  RestriccionHttp(this._politica);

  final PoliticaTrafico _politica;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final cliente = super.createHttpClient(context);
    cliente.connectionFactory = (destino, hostProxy, puertoProxy) {
      if (!_politica.permite(destino)) {
        return Future.error(
          SocketException(
            'Conexión sin cifrar rechazada hacia ${destino.host}: solo se '
            'permite http hacia el host de API_URL; el resto exige https.',
          ),
        );
      }
      final host = hostProxy ?? destino.host;
      final puerto = puertoProxy ?? destino.port;
      // Al reemplazar la fábrica, el cliente ya no abre el canal cifrado por
      // su cuenta: en una conexión directa a https se abre aquí.
      if (destino.isScheme('https') && hostProxy == null) {
        return SecureSocket.startConnect(host, puerto, context: context);
      }
      return Socket.startConnect(host, puerto);
    };
    return cliente;
  }
}
