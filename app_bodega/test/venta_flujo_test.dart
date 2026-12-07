import 'package:flutter/material.dart';
import 'package:app_bodega/presentation/widgets/filtros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support/servidor_falso.dart';

void main() {
  Future<void> nuevaVenta(WidgetTester tester) async {
    await irA(tester, 'Ventas');
    await tocar(tester, find.text('Nueva venta'));
  }

  testWidgets('vender escaneando y cobrar en efectivo', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await nuevaVenta(tester);

    await pistola(tester, '7750000000014');
    await pistola(tester, '7750000000014');
    expect(find.text('S/ 49.80'), findsWidgets);

    await tocar(tester, find.text('Cobrar'));
    await tocar(tester, find.text('S/ 50'));
    expect(find.text('Vuelto: S/ 0.20'), findsOneWidget);
    await tocar(tester, find.text('Confirmar venta'));

    final cuerpo = servidor.hechos('POST', 'ventas').single.cuerpo!;
    expect(cuerpo['medio_pago_id'], 1);
    expect(cuerpo['recibido'], 50);
    expect(cuerpo['referencia_externa'], startsWith('app-'));
    // Sin rebaja no se manda precio: manda el del servidor.
    expect(cuerpo['lineas'], [
      {'presentacion_id': 21, 'cantidad': 2},
    ]);

    expect(find.text('NV-000001'), findsOneWidget);
    expect(find.text('S/ 0.20'), findsOneWidget);
    await tocar(tester, find.byTooltip('Cerrar'));
    await accion(tester, 'Ver resumen');
    expect(find.text('Vendido'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(TarjetasInfo),
        matching: find.text('Ventas'),
      ),
      findsOneWidget,
    );
    await cerrarHoja(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reintentar tras un corte usa la misma referencia', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await nuevaVenta(tester);
    await pistola(tester, '7750000000021');
    servidor.respuestas['POST ventas'] = (_) =>
        throw http.ClientException('se cortó');

    Future<void> cobrar() async {
      await tocar(tester, find.text('Cobrar'));
      await tocar(tester, find.widgetWithText(ChoiceChip, 'Yape'));
      await tocar(tester, find.text('Confirmar venta'));
    }

    await cobrar();
    expect(find.textContaining('No se pudo conectar'), findsOneWidget);

    servidor.respuestas.clear();
    await cobrar();

    final intentos = servidor.hechos('POST', 'ventas');
    expect(intentos, hasLength(2));
    expect(
      intentos[0].cuerpo!['referencia_externa'],
      intentos[1].cuerpo!['referencia_externa'],
    );
    expect(find.text('NV-000001'), findsOneWidget);
  });

  testWidgets('vender suelto muestra lo que calcula el servidor', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Productos');
    await tocar(tester, find.text('Arroz a granel'));
    await tocar(tester, find.text('Vender'));

    await tocar(tester, find.widgetWithText(ChoiceChip, '¼ kg'));
    expect(find.text('Salen 250 g'), findsOneWidget);
    expect(find.text('Total a cobrar: S/ 1.20'), findsOneWidget);
    expect(find.text('Precio: precio de ¼ kg'), findsOneWidget);

    await tocar(tester, find.text('Gramos'));
    await tester.enterText(find.byKey(const Key('operacion-chica')), '300');
    await tester.pumpAndSettle();
    expect(find.text('Salen 300 g'), findsOneWidget);
    await tocar(tester, find.text('Agregar a la venta'));

    await tocar(tester, find.text('Cobrar'));
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Fiado'));
    await tester.enterText(find.byKey(const Key('cobro-cliente')), 'Rosa');
    await tester.pumpAndSettle();
    await tocar(tester, find.text('Confirmar venta'));

    final cuerpo = servidor.hechos('POST', 'ventas').single.cuerpo!;
    expect(cuerpo['cliente'], 'Rosa');
    expect(cuerpo['lineas'], [
      {
        'producto_id': 1,
        'suelto': {'modo': 'chica', 'valor': 300, 'redondear': true},
      },
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no deja cobrar lo que el servidor rechaza', (tester) async {
    await abrirApp(tester, ServidorFalso());
    await nuevaVenta(tester);
    await pistola(tester, '7750000000021');

    await tester.enterText(find.byKey(const Key('venta-cantidad-0')), '9');
    await tester.pumpAndSettle();

    expect(find.textContaining('No alcanza el stock'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Cobrar'))
          .onPressed,
      isNull,
    );

    await tocar(tester, find.byTooltip('Quitar Arroz bolsa 5 kg'));
    expect(find.textContaining('El carrito está vacío'), findsOneWidget);
  });

  testWidgets('sin permiso de rebajar, el precio no se edita', (tester) async {
    await abrirApp(tester, ServidorFalso(rol: 'vendedor'));
    await irA(tester, 'Productos');
    await tocar(tester, find.text('Arroz bolsa 5 kg'));
    // Un vendedor no compra ni ve el kardex.
    expect(find.text('Comprar'), findsNothing);
    expect(find.text('Kardex'), findsNothing);

    await tocar(tester, find.text('Vender'));
    final precio = tester.widget<TextField>(
      find.byKey(const Key('operacion-monto')),
    );
    expect(precio.readOnly, isTrue);
    expect(tester.takeException(), isNull);
  });
}
