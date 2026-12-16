import 'package:app_bodega/presentation/utils/barcode_scanner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/servidor_falso.dart';

void main() {
  /// La cámara no corre en las pruebas: se simula lo que leería.
  void camara(String codigo) {
    final original = BarcodeScanner.scan;
    addTearDown(() => BarcodeScanner.scan = original);
    BarcodeScanner.scan = (_) async => codigo;
  }

  Future<void> recibir(WidgetTester tester) async {
    await irA(tester, 'Compras');
    await tocar(tester, find.text('Acciones'));
    await tocar(tester, find.byTooltip('Registrar compra'));
  }

  testWidgets('recibir un fardo leyendo su código dos veces', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await recibir(tester);

    await pistola(tester, '7750000000021');
    await pistola(tester, '7750000000021');
    expect(find.text('S/ 440.00'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('recepcion-costo-2-22')),
      '230',
    );
    await tester.pumpAndSettle();
    await tocar(tester, find.text('Efectivo'));
    await tocar(tester, find.text('Confirmar compra'));

    final cuerpo = servidor.hechos('POST', 'compras').single.cuerpo!;
    expect(cuerpo['lineas'], [
      {'presentacion_id': 22, 'cantidad': 2, 'costo_unitario': 230},
    ]);
    expect(find.textContaining('Compra registrada'), findsOneWidget);
    // Se vuelve a pedir el producto para ver el stock nuevo.
    expect(servidor.hechos('GET', 'productos/2'), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin decir cómo se paga no se registra', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await recibir(tester);

    await pistola(tester, '7750000000021');
    await tocar(tester, find.text('Confirmar compra'));

    expect(find.text('Elige cómo la pagas.'), findsOneWidget);
    expect(servidor.hechos('POST', 'compras'), isEmpty);
  });

  testWidgets('pagar en efectivo descuenta de la caja', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await recibir(tester);

    await pistola(tester, '7750000000021');
    await tocar(tester, find.text('Efectivo'));
    expect(find.text('El dinero sale de la caja'), findsOneWidget);
    await tocar(tester, find.text('Confirmar compra'));

    final cuerpo = servidor.hechos('POST', 'compras').single.cuerpo!;
    expect(cuerpo['medio_pago_id'], isNotNull);
    expect(cuerpo['de_caja'], isTrue);
    expect(cuerpo.containsKey('por_recibir'), isFalse);
  });

  testWidgets('lo que todavía no llega se guarda por recibir', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await recibir(tester);

    await pistola(tester, '7750000000021');
    await tocar(tester, find.text('Efectivo'));
    await tocar(tester, find.text('Todavía no'));
    await tocar(tester, find.text('Confirmar compra'));

    final cuerpo = servidor.hechos('POST', 'compras').single.cuerpo!;
    expect(cuerpo['por_recibir'], isTrue);
    expect(find.textContaining('Queda por recibir'), findsOneWidget);
  });

  testWidgets('en Recepción de compras se recibe lo que llegó', (tester) async {
    final servidor = ServidorFalso();
    servidor.compras.add({
      'id': 77,
      'fecha': '2026-12-16 09:00:00',
      'total': 34,
      'proveedor': 'Distribuidora Norte',
      'deuda': null,
      'anulada': null,
      'pago': null,
      'lineas': <dynamic>[],
      'por_recibir': [
        {
          'producto': 'Galleta',
          'presentacion': 'Caja x 48',
          'cantidad': 2,
          'importe': 34,
        },
      ],
    });
    await abrirApp(tester, servidor);
    await irA(tester, 'Recepción de compras');

    expect(find.text('Distribuidora Norte'), findsOneWidget);
    expect(find.text('2 × Caja x 48 · Galleta'), findsOneWidget);
    await tocar(tester, find.text('Ya llegó, recibir'));
    await tocar(tester, find.text('Sí, recibir'));

    expect(servidor.hechos('POST', 'compras/77/recibir'), hasLength(1));
    expect(find.text('Nada por recibir'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('un código sin dueño se le pone a un producto', (tester) async {
    camara('999');
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Productos');
    await tocar(tester, find.text('Acciones'));
    await tocar(tester, find.byTooltip('Escanear código'));

    await tocar(tester, find.text('Es de un producto que ya tengo'));
    await tocar(tester, find.text('Saco 50 kg'));

    expect(servidor.hechos('PUT', 'presentaciones/13/codigo').single.cuerpo, {
      'codigo_barras': '999',
    });
    expect(find.textContaining('cód. 999'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('un código nuevo crea el producto y entra a la compra', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await recibir(tester);

    await pistola(tester, '1234567');
    await tocar(tester, find.text('Crear producto nuevo'));
    await tester.enterText(
      find.byKey(const Key('producto-nombre')),
      'Galleta nueva',
    );
    await tocar(tester, find.text('Categoría'));
    await tocar(tester, find.text('Abarrotes').last);
    await tester.enterText(find.byKey(const Key('producto-precio')), '1.5');
    await tocar(tester, find.text('Guardar producto'));

    final cuerpo = servidor.hechos('POST', 'productos').single.cuerpo!;
    expect(cuerpo['nombre'], 'Galleta nueva');
    expect(cuerpo['categoria_id'], 1);
    expect(cuerpo['unidad_base'], 'unidad');
    expect(
      (cuerpo['presentaciones'] as List).single,
      containsPair('codigo_barras', '1234567'),
    );
    expect(find.text('Nueva compra'), findsOneWidget);
    expect(find.text('Galleta nueva'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
