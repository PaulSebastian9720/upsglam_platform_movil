import 'dart:convert';

import 'package:upsglam_movil/modelos/comentario.dart';

/// Un cambio que el servidor avisa por `GET /eventos`. Cada evento trae el id
/// de la publicación afectada y, cuando es un contador, el total ya
/// actualizado, de modo que quien lo recibe no suma ni resta por su cuenta.
sealed class EventoTiempoReal {
  const EventoTiempoReal(this.publicacionId);

  final String publicacionId;

  /// Lee un evento SSE de tipo [tipo] con el JSON [datos]. Devuelve nulo si el
  /// tipo no se conoce, para que un evento nuevo del servidor no rompa la
  /// aplicación. Lanza [FormatException] si falta un dato obligatorio.
  static EventoTiempoReal? deSse(String tipo, String datos) {
    if (tipo != 'me_gusta' &&
        tipo != 'comentario_nuevo' &&
        tipo != 'comentario_eliminado' &&
        tipo != 'publicacion_nueva') {
      return null;
    }
    final json = jsonDecode(datos);
    if (json is! Map<String, dynamic>) {
      throw const FormatException('El evento no es un objeto');
    }
    final publicacionId = json['publicacionId'];
    if (publicacionId is! String) {
      throw const FormatException('El evento no trae la publicación');
    }
    int total(String campo) {
      final valor = json[campo];
      if (valor is! int) throw FormatException('El evento no trae $campo');
      return valor;
    }

    switch (tipo) {
      case 'publicacion_nueva':
        final autorId = json['autorId'];
        if (autorId is! String) {
          throw const FormatException('El evento no trae el autor');
        }
        return PublicacionNuevaRemota(publicacionId, autorId);
      case 'me_gusta':
        return MeGustaRemoto(publicacionId, total('meGusta'));
      case 'comentario_nuevo':
        return ComentarioNuevoRemoto(
          publicacionId,
          total('comentarios'),
          Comentario.deJson(json['comentario'], publicacionId: publicacionId),
        );
      default:
        final comentarioId = json['comentarioId'];
        if (comentarioId is! String) {
          throw const FormatException('El evento no trae el comentario');
        }
        return ComentarioEliminadoRemoto(
          publicacionId,
          total('comentarios'),
          comentarioId,
        );
    }
  }
}

/// Alguien publicó una foto visible para todas las personas. El evento solo
/// identifica la publicación y a su autor: la aplicación no la agrega a la
/// lista, sino que avisa y deja que la persona decida recargar. El servidor
/// no lo envía al autor; aun así, quien lo recibe ignora el de su propia
/// cuenta.
class PublicacionNuevaRemota extends EventoTiempoReal {
  const PublicacionNuevaRemota(super.publicacionId, this.autorId);

  final String autorId;
}

/// Otra persona dio o quitó un me gusta. El evento no dice si el me gusta es
/// mío, porque depende de quien lo recibe: cada pantalla conserva el suyo.
class MeGustaRemoto extends EventoTiempoReal {
  const MeGustaRemoto(super.publicacionId, this.meGusta);

  final int meGusta;
}

/// Cambió la lista de comentarios de una publicación; [comentarios] es el
/// total que queda.
sealed class EventoComentario extends EventoTiempoReal {
  const EventoComentario(super.publicacionId, this.comentarios);

  final int comentarios;
}

class ComentarioNuevoRemoto extends EventoComentario {
  const ComentarioNuevoRemoto(
    super.publicacionId,
    super.comentarios,
    this.comentario,
  );

  final Comentario comentario;
}

class ComentarioEliminadoRemoto extends EventoComentario {
  const ComentarioEliminadoRemoto(
    super.publicacionId,
    super.comentarios,
    this.comentarioId,
  );

  final String comentarioId;
}
