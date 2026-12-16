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

  Future<void> elegirPago(
    WidgetTester tester,
    String nombre, [
    int fila = 0,
  ]) async {
    await tocar(tester, find.byKey(Key('pago-medio-$fila')));
    await tocar(tester, find.text(nombre).last);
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
    await elegirPago(tester, 'Efectivo');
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
    await elegirPago(tester, 'Efectivo');
    expect(find.text('El dinero sale de la caja'), findsOneWidget);
    await tocar(tester, find.text('Confirmar compra'));

    final cuerpo = servidor.hechos('POST', 'compras').single.cuerpo!;
    expect(cuerpo['medio_pago_id'], isNotNull);
    expect(cuerpo['de_caja'], isTrue);
    expect(cuerpo.containsKey('por_recibir'), isFalse);
  });

  testWidgets('pago mixto: el segundo método se lleva lo que falta', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await recibir(tester);

    await pistola(tester, '7750000000021');
    await elegirPago(tester, 'Efectivo');
    await tocar(tester, find.text('Otro método'));
    await elegirPago(tester, 'Yape', 1);
    await tester.enterText(find.byKey(const Key('pago-monto-0')), '100');
    await tester.pumpAndSettle();
    expect(find.text('S/ 120.00'), findsWidgets);
    await tocar(tester, find.text('Confirmar compra'));

    final cuerpo = servidor.hechos('POST', 'compras').single.cuerpo!;
    final pagos = cuerpo['pagos'] as List;
    expect(pagos.map((p) => p['monto']), [100, 120]);
    expect(cuerpo.containsKey('medio_pago_id'), isFalse);
    expect(cuerpo['de_caja'], isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pago mixto: si los montos pasan el total no se envía', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await recibir(tester);

    await pistola(tester, '7750000000021');
    await elegirPago(tester, 'Efectivo');
    await tocar(tester, find.text('Otro método'));
    await elegirPago(tester, 'Yape', 1);
    await tester.enterText(find.byKey(const Key('pago-monto-0')), '999');
    await tester.pumpAndSettle();
    await tocar(tester, find.text('Confirmar compra'));

    expect(find.text('Los montos pasan el total de la compra.'), findsOneWidget);
    expect(servidor.hechos('POST', 'compras'), isEmpty);
  });

  testWidgets('lo que todavía no llega se guarda por recibir', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await recibir(tester);

    await pistola(tester, '7750000000021');
    await elegirPago(tester, 'Efectivo');
    await tocar(tester, find.text('Todavía no'));
    await tocar(tester, find.text('Confirmar compra'));

    final cuerpo = servidor.hechos('POST', 'compras').single.cuerpo!;
    expect(cuerpo['por_recibir'], isTrue);
    expect(find.textContaining('Queda por recibir'), findsOneWidget);
  });

  Map<String, dynamic> pendiente() => {
    'id': 77,
    'fecha': '2026-12-16 09:00:00',
    'total': 34,
    'estado': 'por_recibir',
    'proveedor': 'Distribuidora Norte',
    'deuda': null,
    'anulada': null,
    'pago': null,
    'lineas': <dynamic>[],
    'por_recibir': [
      {
        'indice': 0,
        'producto': 'Galleta',
        'presentacion': 'Caja x 48',
        'pedido': 10,
        'cantidad': 10,
        'importe': 34,
      },
    ],
  };

  testWidgets('en Recepción de compras se recibe lo que llegó', (tester) async {
    final servidor = ServidorFalso();
    servidor.compras.add(pendiente());
    await abrirApp(tester, servidor);
    await irA(tester, 'Recepción de compras');

    expect(find.text('Distribuidora Norte'), findsOneWidget);
    expect(find.text('Faltan 10 × Caja x 48 · Galleta'), findsOneWidget);
    await tocar(tester, find.text('Recibir'));
    await tocar(tester, find.text('Confirmar recepción'));

    final cuerpo = servidor.hechos('POST', 'compras/77/recibir').single.cuerpo!;
    expect(cuerpo['lineas'], [
      {'indice': 0, 'cantidad': 10},
    ]);
    expect(cuerpo['referencia_externa'], isNotEmpty);
    expect(find.text('Nada por recibir'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('si llegó una parte se manda solo esa parte', (tester) async {
    final servidor = ServidorFalso();
    servidor.compras.add(pendiente());
    await abrirApp(tester, servidor);
    await irA(tester, 'Recepción de compras');

    await tocar(tester, find.text('Recibir'));
    await tester.enterText(find.byKey(const Key('cantidad-0')), '6');
    await tocar(tester, find.text('Confirmar recepción'));

    final cuerpo = servidor.hechos('POST', 'compras/77/recibir').single.cuerpo!;
    expect(cuerpo['lineas'], [
      {'indice': 0, 'cantidad': 6},
    ]);
  });

  testWidgets('no deja recibir más de lo que se pidió', (tester) async {
    final servidor = ServidorFalso();
    servidor.compras.add(pendiente());
    await abrirApp(tester, servidor);
    await irA(tester, 'Recepción de compras');

    await tocar(tester, find.text('Recibir'));
    await tester.enterText(find.byKey(const Key('cantidad-0')), '15');
    await tocar(tester, find.text('Confirmar recepción'));

    expect(find.textContaining('como máximo 10'), findsOneWidget);
    expect(servidor.hechos('POST', 'compras/77/recibir'), isEmpty);
  });

  testWidgets('si el resto ya no va a llegar se cierra con su motivo', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    servidor.compras.add(pendiente());
    await abrirApp(tester, servidor);
    await irA(tester, 'Recepción de compras');

    await tocar(tester, find.text('Ya no va a llegar el resto'));
    await tester.enterText(find.byKey(const Key('motivo')), 'No tenía stock');
    await tocar(tester, find.text('Cerrar la compra'));

    expect(servidor.hechos('POST', 'compras/77/finalizar').single.cuerpo, {
      'motivo': 'No tenía stock',
    });
    expect(find.text('Nada por recibir'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desde la compra se devuelve mercadería', (tester) async {
    final servidor = ServidorFalso();
    servidor.compras
      ..clear()
      ..add({
        ...pendiente(),
        'estado': 'recibida',
        'por_recibir': null,
        'devolvible': [
          {
            'linea_id': 5,
            'producto': 'Galleta',
            'presentacion': 'Caja x 48',
            'cantidad': 10,
          },
        ],
      });
    await abrirApp(tester, servidor);
    await irA(tester, 'Compras');

    await tocar(tester, find.text('Distribuidora Norte'));
    await tocar(tester, find.text('Devolver al proveedor'));
    await tester.enterText(find.byKey(const Key('cantidad-5')), '2');
    await tester.enterText(find.byKey(const Key('motivo')), 'Vino vencido');
    await tocar(tester, find.text('Confirmar devolución'));

    final cuerpo = servidor.hechos('POST', 'compras/77/devolver').single.cuerpo!;
    expect(cuerpo['motivo'], 'Vino vencido');
    expect(cuerpo['lineas'], [
      {'linea_id': 5, 'cantidad': 2},
    ]);
  });

  testWidgets('cuando el proveedor devuelve la plata se anota', (tester) async {
    final servidor = ServidorFalso();
    servidor.compras
      ..clear()
      ..add({
        ...pendiente(),
        'estado': 'incompleta',
        'por_recibir': null,
        'dinero': {
          'pagado': 34,
          'debe': 0,
          'por_devolverte': 12,
          'devuelto': 0,
        },
      });
    await abrirApp(tester, servidor);
    await irA(tester, 'Compras');

    await tocar(tester, find.text('Distribuidora Norte'));
    expect(find.text('Te tiene que devolver'), findsOneWidget);
    await tocar(tester, find.text('Ya me devolvió la plata'));
    await tocar(tester, find.byKey(const Key('reembolso-medio')));
    await tocar(tester, find.text('Efectivo').last);
    await tocar(tester, find.text('Guardar'));

    expect(servidor.hechos('POST', 'compras/77/reembolso').single.cuerpo, {
      'medio_pago_id': 1,
      'a_caja': true,
    });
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
