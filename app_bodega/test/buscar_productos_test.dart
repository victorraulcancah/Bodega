import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/servidor_falso.dart';

void main() {
  Future<void> abrirBuscador(WidgetTester tester) async {
    await irA(tester, 'Ventas');
    await accion(tester, 'Nueva nota de venta');
    await tocar(tester, find.text('Buscar productos'));
  }

  Future<void> escribir(WidgetTester tester, String clave, String texto) async {
    await tester.enterText(find.byKey(Key(clave)), texto);
    await tester.pumpAndSettle();
  }

  testWidgets('se eligen varios con unidad y cantidad y entran juntos', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await abrirBuscador(tester);

    expect(find.text('2 productos'), findsOneWidget);
    // Un producto por tarjeta, con su stock.
    expect(find.text('137.5 kg'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Agregar'))
          .onPressed,
      isNull,
    );

    await tocar(tester, find.text('Arroz a granel'));
    await tocar(tester, find.widgetWithText(ChoiceChip, '¼ kg'));
    await tocar(tester, find.text('Arroz bolsa 5 kg'));
    await escribir(tester, 'cantidad-2', '3');
    expect(find.text('2 elegidos'), findsOneWidget);

    await tocar(tester, find.text('Agregar (2)'));

    // El precio de cada línea lo puso el servidor.
    expect(find.text('Suelto: 250 g'), findsOneWidget);
    expect(find.text('S/ 1.20'), findsOneWidget);
    expect(find.text('S/ 74.70'), findsOneWidget);
    expect(find.text('S/ 75.90'), findsOneWidget);
    expect(servidor.hechos('POST', 'ventas/cotizar').last.cuerpo!['lineas'], [
      {
        'producto_id': 1,
        'suelto': {'modo': 'medida', 'valor': 0.25, 'redondear': true},
      },
      {'presentacion_id': 21, 'cantidad': 3},
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cambiar la unidad: gramos, soles o por saco', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await abrirBuscador(tester);

    await tocar(tester, find.text('Arroz a granel'));
    await tocar(tester, find.byKey(const Key('unidad-1')));
    await tocar(tester, find.text('Gramos sueltos').last);
    // Propone 250 g.
    expect(find.widgetWithText(TextField, '250'), findsOneWidget);
    await escribir(tester, 'cantidad-1', '300');

    await tocar(tester, find.byKey(const Key('unidad-1')));
    await tocar(tester, find.text('Saco 50 kg · S/ 185.00').last);
    // El stock se cuenta en la unidad elegida.
    expect(find.text('2.75 disp.'), findsOneWidget);
    await escribir(tester, 'cantidad-1', '2');
    await tocar(tester, find.text('Agregar (1)'));

    expect(servidor.hechos('POST', 'ventas/cotizar').last.cuerpo!['lineas'], [
      {'presentacion_id': 13, 'cantidad': 2},
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('buscar y filtrar no pierde lo marcado', (tester) async {
    await abrirApp(tester, ServidorFalso());
    await abrirBuscador(tester);

    await tocar(tester, find.text('Arroz a granel'));
    await filtrar(tester, () async {
      await tocar(tester, find.byKey(const ValueKey('Marca-null')));
      await tocar(tester, find.text('Costeño').last);
    });

    expect(find.text('1 producto'), findsOneWidget);
    expect(find.text('Arroz a granel'), findsNothing);
    expect(find.text('1 elegido'), findsOneWidget);
    expect(find.text('Agregar (1)'), findsOneWidget);

    await filtrar(tester, () => tocar(tester, find.text('Restablecer')));
    expect(find.text('2 productos'), findsOneWidget);

    // Por varias palabras o por el código de barras.
    await escribir(tester, 'elegir-buscar', 'granel arroz');
    expect(find.text('1 producto'), findsOneWidget);
    await escribir(tester, 'elegir-buscar', '7750000000021');
    expect(find.text('Arroz bolsa 5 kg'), findsOneWidget);
    await escribir(tester, 'elegir-buscar', 'leche');
    expect(find.text('Ningún producto coincide'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('una cantidad vacía no se agrega', (tester) async {
    await abrirApp(tester, ServidorFalso());
    await abrirBuscador(tester);

    await tocar(tester, find.text('Arroz bolsa 5 kg'));
    await escribir(tester, 'cantidad-2', '');

    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Agregar'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('en la compra entra lo marcado con su cantidad', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Compras');
    await tocar(tester, find.text('Acciones'));
    await tocar(tester, find.byTooltip('Registrar compra'));
    await tocar(tester, find.text('Buscar productos'));

    await tocar(tester, find.text('Arroz a granel'));
    await escribir(tester, 'cantidad-1', '3');
    await tocar(tester, find.text('Agregar (1)'));

    // Propone primero como se suele comprar.
    expect(find.text('Saco 50 kg'), findsOneWidget);
    await tocar(tester, find.byKey(const Key('pago-medio-0')));
    await tocar(tester, find.text('Efectivo').last);
    await tocar(tester, find.text('Confirmar compra'));

    final lineas =
        servidor.hechos('POST', 'compras').single.cuerpo!['lineas'] as List;
    expect(lineas.single, containsPair('presentacion_id', 13));
    expect(lineas.single, containsPair('cantidad', 3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('cabe en un teléfono chico con letra grande', (tester) async {
    await abrirApp(
      tester,
      ServidorFalso(),
      tamano: const Size(320, 640),
      letra: 1.4,
    );
    await abrirBuscador(tester);
    await filtrar(tester, () async {});
    await tocar(tester, find.byTooltip('Filtros'));
    expect(tester.takeException(), isNull);
    await tocar(tester, find.text('Restablecer'));
    await tocar(tester, find.text('Aplicar filtros'));
    await tocar(tester, find.text('Arroz a granel'));

    expect(tester.takeException(), isNull);
  });
}
