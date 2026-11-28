import 'package:app_bodega/data/catalogo_demo.dart';
import 'package:app_bodega/presentation/pages/main_shell_page.dart';
import 'package:app_bodega/presentation/utils/barcode_scanner.dart';
import 'package:app_bodega/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late CatalogoDemo catalogo;

  Future<void> abrir(WidgetTester tester, String modulo) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);

    catalogo = CatalogoDemo();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MainShellPage(catalogo: catalogo),
      ),
    );
    await tester.pumpAndSettle();

    final enBarra = find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(modulo),
    );
    if (enBarra.evaluate().isEmpty) {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Más'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(modulo));
      await tester.tap(find.text(modulo));
    } else {
      await tester.tap(enBarra);
    }
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, Finder objetivo) async {
    await tester.ensureVisible(objetivo);
    await tester.pumpAndSettle();
    await tester.tap(objetivo);
    await tester.pumpAndSettle();
  }

  /// Lo que hace una pistola lectora: escribe el código y manda Enter.
  Future<void> pistola(WidgetTester tester, String codigo) async {
    await tester.enterText(
      find.widgetWithText(TextField, 'Escanea o escribe el código'),
      codigo,
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  /// La cámara no corre en las pruebas: se simula lo que leería.
  void camara(String codigo) {
    final original = BarcodeScanner.scan;
    addTearDown(() => BarcodeScanner.scan = original);
    BarcodeScanner.scan = (_) async => codigo;
  }

  testWidgets('recibir un fardo leyendo su código dos veces', (tester) async {
    await abrir(tester, 'Compras');
    await tocar(tester, find.text('Acciones'));
    await tocar(tester, find.byTooltip('Registrar compra'));

    await pistola(tester, '7750000000021');
    await pistola(tester, '7750000000021');

    expect(find.text('Fardo x 10'), findsOneWidget);
    expect(find.text('S/ 440.00'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('recepcion-costo-2-2')), '230');
    await tester.pumpAndSettle();
    expect(find.text('S/ 460.00'), findsOneWidget);

    await tocar(tester, find.text('Confirmar compra'));

    expect(catalogo.producto(2).stock, 57);
    expect(find.textContaining('Compra registrada'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('un código nuevo crea el producto y entra a la compra', (
    tester,
  ) async {
    await abrir(tester, 'Compras');
    await tocar(tester, find.text('Acciones'));
    await tocar(tester, find.byTooltip('Registrar compra'));

    await pistola(tester, '1234567');
    await tocar(tester, find.text('Crear producto nuevo'));
    expect(find.text('1234567'), findsOneWidget);

    await tocar(tester, find.text('Caja de galletas'));
    await tocar(tester, find.text('Guardar producto'));

    expect(find.text('Galleta Wafer vainilla'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('recepcion-cantidad-4-1')),
      '12',
    );
    await tester.enterText(
      find.byKey(const Key('recepcion-costo-4-1')),
      '0.70',
    );
    await tester.pumpAndSettle();
    await tocar(tester, find.text('Confirmar compra'));

    expect(catalogo.producto(4).stock, 12);
    expect(catalogo.producto(4).costoPromedio, 0.7);
    expect(tester.takeException(), isNull);
  });

  testWidgets('escanear con la cámara abre la compra con lo leído', (
    tester,
  ) async {
    camara('7750000000045');
    await abrir(tester, 'Compras');
    await tocar(tester, find.text('Acciones'));
    await tocar(tester, find.byTooltip('Escanear producto'));

    expect(find.text('Galleta Soda San Jorge'), findsOneWidget);
    expect(find.text('Caja x 48'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('un código sin dueño se le pone a un producto que ya existe', (
    tester,
  ) async {
    camara('999');
    await abrir(tester, 'Productos');
    await tocar(tester, find.text('Acciones'));
    await tocar(tester, find.byTooltip('Escanear código'));

    await tocar(tester, find.text('Es de un producto que ya tengo'));
    await tester.scrollUntilVisible(
      find.text('Saco 50 kg'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tocar(tester, find.text('Saco 50 kg'));

    expect(catalogo.buscarPorCodigo('999')!.producto.id, 1);
    expect(find.textContaining('cód. 999'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('vender suelto por fracción, gramos, monto y medio quintal', (
    tester,
  ) async {
    await abrir(tester, 'Productos');
    await tocar(tester, find.text('Arroz Costeño a granel'));
    await tocar(tester, find.text('Vender'));

    await tocar(tester, find.widgetWithText(ChoiceChip, '¼ kg'));
    expect(find.text('Salen 250 g'), findsOneWidget);
    expect(find.text('Total a cobrar: S/ 1.20'), findsOneWidget);

    await tocar(tester, find.text('Gramos'));
    await tester.enterText(find.byKey(const Key('operacion-chica')), '300');
    await tester.pumpAndSettle();
    expect(find.text('Salen 300 g'), findsOneWidget);
    expect(find.text('Precio: redondeado a favor del cliente'), findsOneWidget);

    await tocar(tester, find.text('Por S/'));
    expect(find.text('Salen 476 g'), findsOneWidget);
    expect(find.text('Total a cobrar: S/ 2.00'), findsOneWidget);

    await tocar(tester, find.widgetWithText(ChoiceChip, '½ quintal 23 kg'));
    expect(find.text('Salen 23 kg'), findsOneWidget);
    await tocar(tester, find.text('Guardar venta'));

    expect(catalogo.producto(1).stock, 114.5);
    expect(tester.takeException(), isNull);
  });
}
