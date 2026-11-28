import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:upsglam_movil/componentes/imagen_app.dart';
import 'package:upsglam_movil/componentes/imagen_con_clave.dart';

void main() {
  test(
    'dos direcciones con la misma clave son la misma imagen en el caché',
    () {
      const a = ImagenConClave(
        url: 'http://s/r.jpg?firma=1',
        clave: 'resultados/yo/1.jpg',
      );
      const b = ImagenConClave(
        url: 'http://s/r.jpg?firma=2',
        clave: 'resultados/yo/1.jpg',
      );
      const otra = ImagenConClave(
        url: 'http://s/r.jpg?firma=1',
        clave: 'resultados/yo/2.jpg',
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(otra));
    },
  );

  testWidgets('ImagenApp con clave usa la clave como identidad de la imagen', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 100,
          height: 100,
          child: ImagenApp.recurso(
            'http://servidor/r.jpg?firma=1',
            clave: 'resultados/yo/1.jpg',
            descripcion: 'Resultado',
          ),
        ),
      ),
    );
    final imagen = tester.widget<Image>(find.byType(Image));
    final proveedor = (imagen.image as ResizeImage).imageProvider;
    expect(proveedor, isA<ImagenConClave>());
    expect((proveedor as ImagenConClave).clave, 'resultados/yo/1.jpg');
  });

  testWidgets('sin clave usa la dirección, como antes', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 100,
          height: 100,
          child: ImagenApp.recurso(
            'http://servidor/r.jpg',
            descripcion: 'Resultado',
          ),
        ),
      ),
    );
    final imagen = tester.widget<Image>(find.byType(Image));
    expect((imagen.image as ResizeImage).imageProvider, isA<NetworkImage>());
  });
}
