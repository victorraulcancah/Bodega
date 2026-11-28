import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/servidor_falso.dart';

void main() {
  /// Deja que se vaya el aviso de abajo, que tapa los botones.
  Future<void> sinAvisos(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  testWidgets('abrir la caja, sacar dinero y cerrarla contando', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Caja');
    expect(find.text('La caja está cerrada'), findsOneWidget);

    await tocar(tester, find.widgetWithText(FilledButton, 'Abrir caja').first);
    await tester.enterText(find.byKey(const Key('caja-monto')), '50');
    await tocar(tester, find.widgetWithText(FilledButton, 'Abrir caja').last);
    expect(find.text('Efectivo esperado'), findsOneWidget);
    await sinAvisos(tester);

    await tocar(tester, find.widgetWithText(OutlinedButton, 'Egreso'));
    await tester.enterText(find.byKey(const Key('caja-monto')), '12.50');
    await tocar(tester, find.text('Servicios'));
    await tocar(tester, find.text('Guardar'));

    final movimiento = servidor.hechos('POST', 'caja/movimientos').single;
    expect(movimiento.cuerpo, containsPair('tipo', 'egreso'));
    expect(movimiento.cuerpo, containsPair('monto', 12.5));
    expect(movimiento.cuerpo, containsPair('motivo', 'Servicios'));
    expect(movimiento.cuerpo!['referencia_externa'], startsWith('app-'));
    expect(find.text('S/ 37.50'), findsOneWidget);

    await tocar(tester, find.widgetWithText(FilledButton, 'Cerrar caja'));
    await tester.enterText(find.byKey(const Key('caja-contado')), '36');
    await tester.pumpAndSettle();
    expect(find.text('Faltan S/ 1.50'), findsOneWidget);
    await tocar(tester, find.widgetWithText(FilledButton, 'Cerrar caja').last);

    expect(servidor.hechos('POST', 'caja/cerrar').single.cuerpo, {
      'caja_id': 1,
      'monto_contado': 36,
      'observacion': null,
    });
    expect(find.text('La caja está cerrada'), findsOneWidget);
    expect(find.text('Cierres anteriores'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('una venta en efectivo entra a la caja del Inicio', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    expect(find.text('Caja cerrada'), findsOneWidget);

    await irA(tester, 'Ventas');
    await tocar(tester, find.text('Nueva venta'));
    expect(find.textContaining('La caja está cerrada'), findsOneWidget);
    await tocar(tester, find.byTooltip('Cerrar'));

    await irA(tester, 'Caja');
    await tocar(tester, find.widgetWithText(FilledButton, 'Abrir caja').first);
    await tester.enterText(find.byKey(const Key('caja-monto')), '10');
    await tocar(tester, find.widgetWithText(FilledButton, 'Abrir caja').last);
    await sinAvisos(tester);

    await irA(tester, 'Ventas');
    await tocar(tester, find.text('Nueva venta'));
    expect(find.textContaining('La caja está cerrada'), findsNothing);
    await pistola(tester, '7750000000014');
    await tocar(tester, find.text('Cobrar'));
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Yape'));
    expect(find.text('Yape 999 888 777'), findsOneWidget);
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Efectivo'));
    await tocar(tester, find.text('Confirmar venta'));
    await tocar(tester, find.byTooltip('Cerrar'));

    await irA(tester, 'Inicio');
    expect(find.text('En caja'), findsOneWidget);
    // 10 de apertura más 24.90 cobrados.
    expect(find.text('S/ 34.90'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el dueño crea un método de pago propio', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Métodos de pago');
    expect(find.text('Digital · Yape 999 888 777'), findsOneWidget);

    await tocar(tester, find.text('Nuevo método'));
    await tester.enterText(find.byKey(const Key('medio-nombre')), 'Tarjeta');
    await tocar(tester, find.text('Guardar método'));

    expect(servidor.hechos('POST', 'medios-pago').single.cuerpo, {
      'nombre': 'Tarjeta',
      'tipo': 'digital',
      'detalle': null,
    });
    expect(find.text('Tarjeta'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin permiso de caja no se ve ni se consulta', (tester) async {
    final servidor = ServidorFalso(rol: 'vendedor');
    await abrirApp(tester, servidor);

    expect(find.text('En caja'), findsNothing);
    expect(enLaBarra('Más'), findsNothing);
    expect(servidor.hechos('GET', 'caja'), isEmpty);
  });
}
