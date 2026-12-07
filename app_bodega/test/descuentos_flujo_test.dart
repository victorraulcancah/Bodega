import 'package:app_bodega/presentation/widgets/filtros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/servidor_falso.dart';

void main() {
  Future<void> escribir(WidgetTester tester, String clave, String texto) async {
    await tester.ensureVisible(find.byKey(Key(clave)));
    await tester.enterText(find.byKey(Key(clave)), texto);
    await tester.pumpAndSettle();
  }

  /// Abre el mostrador y escanea un fardo de arroz (S/ 235).
  Future<void> conUnFardo(WidgetTester tester) async {
    await irA(tester, 'Ventas');
    await tocar(tester, find.text('Nueva venta'));
    await pistola(tester, '7750000000021');
  }

  testWidgets('un descuento en porcentaje a un producto', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await conUnFardo(tester);

    await tocar(
      tester,
      find.byTooltip('Descuento o regalo de Arroz bolsa 5 kg'),
    );
    await tocar(tester, find.widgetWithText(ChoiceChip, 'En porcentaje (%)'));
    await escribir(tester, 'rebaja-valor', '10');
    expect(find.text('Quedaría en S/ 211.50.'), findsOneWidget);
    await tocar(tester, find.text('Aplicar'));

    expect(servidor.hechos('POST', 'ventas/cotizar').last.cuerpo!['lineas'], [
      {
        'presentacion_id': 22,
        'cantidad': 1,
        'descuento': {'tipo': 'porcentaje', 'valor': 10},
      },
    ]);
    expect(find.text('Descuento −S/ 23.50'), findsOneWidget);
    expect(find.text('S/ 211.50'), findsWidgets);

    await tocar(tester, find.text('Cobrar'));
    await tocar(tester, find.text('Confirmar venta'));
    // La nota dice cuánto se rebajó.
    expect(find.text('Descuentos'), findsOneWidget);
    expect(find.text('Sin descuentos'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('un descuento no puede ser todo el valor', (tester) async {
    await abrirApp(tester, ServidorFalso());
    await conUnFardo(tester);

    await tocar(
      tester,
      find.byTooltip('Descuento o regalo de Arroz bolsa 5 kg'),
    );
    await tocar(tester, find.widgetWithText(ChoiceChip, 'En soles (S/)'));
    await escribir(tester, 'rebaja-valor', '235');
    expect(
      find.text('El descuento debe ser menor que S/ 235.00.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Aplicar'))
          .onPressed,
      isNull,
    );
    await tocar(tester, find.widgetWithText(ChoiceChip, 'En porcentaje (%)'));
    await escribir(tester, 'rebaja-valor', '100');
    expect(
      find.textContaining('El porcentaje debe ser menos de 100'),
      findsOneWidget,
    );
  });

  testWidgets('regalar un producto', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await conUnFardo(tester);
    await pistola(tester, '7750000000014');

    await tocar(
      tester,
      find.byTooltip('Descuento o regalo de Arroz bolsa 5 kg').first,
    );
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Regalo'));
    await tocar(tester, find.text('Aplicar'));

    final lineas =
        servidor.hechos('POST', 'ventas/cotizar').last.cuerpo!['lineas']
            as List;
    expect(lineas.first, containsPair('regalo', true));
    expect(lineas.last.containsKey('regalo'), isFalse);
    expect(find.text('Regalo · vale S/ 235.00'), findsOneWidget);
    expect(find.text('Regalos (lo que valen)'), findsOneWidget);

    await tocar(tester, find.text('Cobrar'));
    await tocar(tester, find.text('Confirmar venta'));
    expect(find.text('Gratis'), findsOneWidget);
    expect(find.text('Regalo · vale S/ 235.00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('un descuento a toda la venta', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await conUnFardo(tester);

    await tocar(tester, find.text('Descuento a toda la venta'));
    await tocar(tester, find.widgetWithText(ChoiceChip, 'En soles (S/)'));
    await escribir(tester, 'rebaja-valor', '5');
    await tocar(tester, find.text('Aplicar'));

    expect(
      servidor.hechos('POST', 'ventas/cotizar').last.cuerpo!['descuento'],
      {'tipo': 'monto', 'valor': 5},
    );
    expect(find.text('Descuento de S/ 5.00 · cambiar'), findsOneWidget);
    expect(find.text('S/ 230.00'), findsWidgets);

    await tocar(tester, find.text('Cobrar'));
    await tocar(tester, find.text('Confirmar venta'));
    expect(servidor.hechos('POST', 'ventas').single.cuerpo!['descuento'], {
      'tipo': 'monto',
      'valor': 5,
    });

    expect(tester.takeException(), isNull);
  });

  testWidgets('se puede quitar el descuento de toda la venta', (tester) async {
    await abrirApp(tester, ServidorFalso());
    await conUnFardo(tester);

    await tocar(tester, find.text('Descuento a toda la venta'));
    await tocar(tester, find.widgetWithText(ChoiceChip, 'En porcentaje (%)'));
    await escribir(tester, 'rebaja-valor', '10');
    await tocar(tester, find.text('Aplicar'));
    expect(find.text('Descuento de 10 % · cambiar'), findsOneWidget);

    await tocar(tester, find.text('Descuento de 10 % · cambiar'));
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Sin descuento'));
    await tocar(tester, find.text('Quitar descuento'));
    expect(find.text('Descuento a toda la venta'), findsOneWidget);
    expect(find.text('S/ 235.00'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin permiso no se ofrece descontar ni regalar', (tester) async {
    await abrirApp(tester, ServidorFalso(rol: 'vendedor'));
    await conUnFardo(tester);

    expect(
      find.byTooltip('Descuento o regalo de Arroz bolsa 5 kg'),
      findsNothing,
    );
    expect(find.text('Descuento a toda la venta'), findsNothing);
    expect(find.byType(TarjetasInfo), findsNothing);
  });

  testWidgets('cabe en un teléfono chico con letra grande', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor, tamano: const Size(320, 640), letra: 1.4);
    await conUnFardo(tester);
    await tester.scrollUntilVisible(
      find.text('Descuento a toda la venta'),
      150,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tocar(tester, find.text('Descuento a toda la venta'));
    await tocar(tester, find.widgetWithText(ChoiceChip, 'En porcentaje (%)'));
    await escribir(tester, 'rebaja-valor', '10');
    await tocar(tester, find.text('Aplicar'));

    expect(tester.takeException(), isNull);
  });
}
