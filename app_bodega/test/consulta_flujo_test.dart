import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/servidor_falso.dart';

void main() {
  final lupa = find.byTooltip('Buscar DNI o RUC');

  Future<void> escribir(WidgetTester tester, String clave, String texto) async {
    await tester.ensureVisible(find.byKey(Key(clave)));
    await tester.enterText(find.byKey(Key(clave)), texto);
    await tester.pumpAndSettle();
  }

  testWidgets('un cliente nuevo se llena con su RUC', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Clientes');
    await tocar(tester, find.text('Nuevo cliente'));

    // Con el número a medias la lupa no hace nada.
    await escribir(tester, 'contacto-documento', '2010');
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.search).last,
          )
          .onPressed,
      isNull,
    );

    await escribir(tester, 'contacto-documento', '20100000001');
    await tocar(tester, lupa);
    expect(find.text('DISTRIBUIDORA PRUEBA SAC'), findsOneWidget);
    expect(find.text('AV. PRUEBA 123'), findsOneWidget);
    expect(find.text('ACTIVO · HABIDO'), findsOneWidget);

    await tocar(tester, find.text('Guardar'));
    final cuerpo = servidor.hechos('POST', 'clientes').single.cuerpo!;
    expect(cuerpo['nombre'], 'DISTRIBUIDORA PRUEBA SAC');
    expect(cuerpo['direccion'], 'AV. PRUEBA 123');
    expect(tester.takeException(), isNull);
  });

  testWidgets('la factura se llena con el RUC al cobrar', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Ventas');
    await accion(tester, 'Nueva nota de venta');
    await pistola(tester, '7750000000021');
    await tocar(tester, find.text('Cobrar'));
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Factura'));

    await escribir(tester, 'comprobante-documento', '20999999999');
    await tocar(tester, lupa);
    expect(find.text('No se encontraron datos de ese número.'), findsOneWidget);

    await escribir(tester, 'comprobante-documento', '20100000001');
    expect(find.text('No se encontraron datos de ese número.'), findsNothing);
    await tocar(tester, lupa);
    await tocar(tester, find.text('Confirmar venta'));

    final comprobante =
        servidor.hechos('POST', 'ventas').single.cuerpo!['comprobante'] as Map;
    expect(comprobante['cliente'], containsPair('num_doc', '20100000001'));
    expect(
      comprobante['cliente'],
      containsPair('nombre', 'DISTRIBUIDORA PRUEBA SAC'),
    );
    expect(tester.takeException(), isNull);
  });
}
