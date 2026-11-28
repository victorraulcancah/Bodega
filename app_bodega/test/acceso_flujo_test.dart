import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/servidor_falso.dart';

void main() {
  testWidgets('el dueño crea un rol marcando permisos', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Roles y accesos');
    expect(find.text('Cajero'), findsOneWidget);

    // Con una sola acción, el botón la nombra directamente.
    await tocar(tester, find.text('Nuevo rol'));
    await tester.enterText(find.byKey(const Key('rol-nombre')), 'Vendedor 2');
    // Marcar una acción incluye ver el módulo.
    await tocar(tester, find.text('Vender y cobrar'));
    await tocar(tester, find.text('Guardar rol'));

    final cuerpo = servidor.hechos('POST', 'roles').single.cuerpo!;
    expect(cuerpo['nombre'], 'Vendedor 2');
    expect(cuerpo['permisos'], unorderedEquals(['ventas.ver', 'ventas.crear']));
    expect(find.text('Vendedor 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el dueño crea un usuario con un rol', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Usuarios');

    await tocar(tester, find.text('Nuevo usuario'));
    await tester.enterText(find.byKey(const Key('usuario-nombre')), 'Pedro');
    await tester.enterText(
      find.byKey(const Key('usuario-email')),
      'pedro@bodega.test',
    );
    await tocar(tester, find.byKey(const Key('usuario-rol')));
    await tocar(tester, find.text('Cajero').last);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('usuario-clave')),
        matching: find.byType(TextField),
      ),
      'clave-segura',
    );
    await tocar(tester, find.text('Crear usuario'));

    expect(servidor.hechos('POST', 'usuarios').single.cuerpo, {
      'name': 'Pedro',
      'email': 'pedro@bodega.test',
      'password': 'clave-segura',
      'rol_id': 7,
    });
    expect(tester.takeException(), isNull);
  });
}
