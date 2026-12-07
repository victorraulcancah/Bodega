import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/servidor_falso.dart';

void main() {
  Future<void> escribir(WidgetTester tester, String clave, String texto) async {
    await tester.ensureVisible(find.byKey(Key(clave)));
    await tester.enterText(find.byKey(Key(clave)), texto);
    await tester.pumpAndSettle();
  }

  /// Vende un fardo (S/ 235) y se queda en su nota de venta.
  Future<void> venderUnFardo(WidgetTester tester, {String? comprobante}) async {
    await irA(tester, 'Ventas');
    await tocar(tester, find.text('Nueva venta'));
    await pistola(tester, '7750000000021');
    await tocar(tester, find.text('Cobrar'));
    if (comprobante != null) {
      await tocar(tester, find.widgetWithText(ChoiceChip, comprobante));
    }
    await tocar(tester, find.text('Confirmar venta'));
  }

  testWidgets('corregir lo que se llevó y cómo pagó', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await venderUnFardo(tester);

    await tocar(tester, find.text('Editar venta'));
    expect(find.text('Corregir NV-000001'), findsOneWidget);
    await escribir(tester, 'venta-cantidad-0', '2');
    expect(find.text('S/ 470.00'), findsWidgets);
    expect(servidor.hechos('POST', 'ventas/1/cotizar').last.cuerpo!['lineas'], [
      {'linea_id': 1, 'cantidad': 2},
    ]);

    await tocar(tester, find.text('Continuar'));
    expect(find.text('Cómo se pagó'), findsOneWidget);
    // Es del turno abierto: no hay nada que preguntar sobre la caja.
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Yape'));
    expect(find.byType(SwitchListTile), findsNothing);
    await tocar(tester, find.text('Guardar cambios'));

    final cambio = servidor.hechos('PUT', 'ventas/1').single.cuerpo!;
    expect(cambio['medio_pago_id'], 2);
    expect(cambio['mover_caja'], isTrue);
    expect(cambio['referencia_externa'], isNotNull);
    expect(find.textContaining('antes S/ 235.00 en Efectivo'), findsOneWidget);
    // No se cobró otra venta.
    expect(servidor.hechos('POST', 'ventas'), hasLength(1));

    await tocar(tester, find.byTooltip('Cerrar'));
    expect(find.textContaining('· Corregida'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('una venta de otro turno pregunta si se mueve el dinero', (
    tester,
  ) async {
    final servidor = ServidorFalso()..delTurno = false;
    await abrirApp(tester, servidor, tamano: const Size(320, 640), letra: 1.3);
    await venderUnFardo(tester);

    // En un teléfono chico hay que bajar hasta el botón.
    await tester.scrollUntilVisible(
      find.text('Editar venta'),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await tocar(tester, find.text('Editar venta'));
    await tocar(tester, find.text('Continuar'));
    expect(find.byType(SwitchListTile), findsNothing);
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Yape'));
    expect(find.text('Salen de la caja de ahora S/ 235.00'), findsOneWidget);
    await tocar(tester, find.byType(SwitchListTile));
    await tocar(tester, find.text('Guardar cambios'));

    expect(
      servidor.hechos('PUT', 'ventas/1').single.cuerpo!['mover_caja'],
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('el fiado corregido sigue con su cliente', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Ventas');
    await tocar(tester, find.text('Nueva venta'));
    await pistola(tester, '7750000000021');
    await tocar(tester, find.text('Cobrar'));
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Fiado'));
    await escribir(tester, 'cobro-cliente', 'Rosa');
    await tocar(tester, find.text('Confirmar venta'));
    servidor.ventas.first['cliente_id'] = 1;
    await tocar(tester, find.byTooltip('Cerrar'));

    // Se abre desde la lista de otros días.
    await filtrar(
      tester,
      () => tocar(tester, find.widgetWithText(ChoiceChip, '7 días')),
    );
    expect(
      servidor.hechos('GET', 'ventas').last.consulta.keys,
      containsAll(['desde', 'hasta']),
    );
    await accion(tester, 'Ver resumen');
    expect(find.text('Ventas de los últimos 7 días'), findsOneWidget);
    await cerrarHoja(tester);
    await tocar(tester, find.textContaining('NV-000001'));
    await tocar(tester, find.text('Editar venta'));
    await tocar(tester, find.text('Continuar'));
    await tocar(tester, find.text('Guardar cambios'));

    final cambio = servidor.hechos('PUT', 'ventas/1').single.cuerpo!;
    expect(cambio['cliente'], 'Rosa');
    expect(cambio['cliente_id'], 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('se puede volver a elegir lo que la venta dejó sin stock', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await venderUnFardo(tester);
    await tocar(tester, find.byTooltip('Cerrar'));
    // Con esa venta se acabó; Almacén vuelve a pedir el catálogo.
    servidor.productos[1]['stock'] = 0;
    await irA(tester, 'Almacén');
    await irA(tester, 'Ventas');

    // En una venta nueva no queda nada que elegir...
    await tocar(tester, find.text('Nueva venta'));
    await tocar(tester, find.text('Buscar productos'));
    expect(find.text('Sin stock'), findsOneWidget);
    await tocar(tester, find.byTooltip('Cerrar'));
    await tocar(tester, find.byTooltip('Cerrar'));

    // ...pero al corregir sí está lo que esa venta se llevó.
    await tocar(tester, find.textContaining('NV-000001'));
    await tocar(tester, find.text('Editar venta'));
    await tocar(tester, find.text('Buscar productos'));
    expect(find.text('Sin stock'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin permiso no se ofrece editar', (tester) async {
    await abrirApp(tester, ServidorFalso(rol: 'vendedor'));
    await venderUnFardo(tester);

    expect(find.text('NV-000001'), findsOneWidget);
    expect(find.text('Editar venta'), findsNothing);
    expect(find.textContaining('Corregir'), findsNothing);
  });

  testWidgets('con boleta se anula y se vuelve a cobrar', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await venderUnFardo(tester, comprobante: 'Boleta');

    expect(find.text('Editar venta'), findsNothing);
    await tocar(tester, find.text('Corregir: anular y cobrar de nuevo'));
    await escribir(tester, 'motivo', 'Se cobró mal');
    await tocar(tester, find.widgetWithText(FilledButton, 'Anular'));

    expect(servidor.hechos('POST', 'ventas/1/anular'), hasLength(1));
    expect(find.text('Cobrar de nuevo'), findsOneWidget);
    expect(find.text('Reemplaza a B001-1'), findsOneWidget);
    await escribir(tester, 'venta-cantidad-0', '1');
    await tocar(tester, find.text('Cobrar'));
    await tocar(tester, find.text('Confirmar venta'));

    final nueva = servidor.hechos('POST', 'ventas').last.cuerpo!;
    expect(nueva['lineas'], [
      {'presentacion_id': 22, 'cantidad': 1},
    ]);
    expect(nueva['comprobante']['tipo'], 'boleta');
    expect(find.text('NV-000002'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('un cobro ya pagado se ve y se corrige', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor, tamano: const Size(320, 640), letra: 1.3);
    await irA(tester, 'Cuentas por cobrar');

    await filtrar(
      tester,
      () => tocar(tester, find.widgetWithText(ChoiceChip, 'Pagadas')),
    );
    await accion(tester, 'Ver resumen');
    expect(find.text('Ya cobrado'), findsOneWidget);
    await cerrarHoja(tester);
    await tocar(tester, find.text('Rosa Quispe'));
    expect(find.text('Registrar cobro'), findsNothing);
    await tocar(tester, find.byTooltip('Cambiar cobro'));
    expect(find.text('Era S/ 20.00 en Yape'), findsOneWidget);
    await escribir(tester, 'abono-monto', '15');
    await tocar(tester, find.text('Guardar cambios'));

    final cambio = servidor.hechos('PUT', 'abonos/4').single.cuerpo!;
    expect(cambio['monto'], 15);
    expect(cambio['medio_pago_id'], 2);
    expect(cambio.containsKey('de_caja'), isFalse);
    expect(find.text('Volvió a pendientes.'), findsOneWidget);
    expect(find.text('Nada pagado todavía'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
