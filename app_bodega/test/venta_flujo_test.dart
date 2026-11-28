import 'package:app_bodega/data/catalogo_demo.dart';
import 'package:app_bodega/data/ventas_demo.dart';
import 'package:app_bodega/domain/entities/venta.dart';
import 'package:app_bodega/presentation/pages/main_shell_page.dart';
import 'package:app_bodega/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late CatalogoDemo catalogo;
  late VentasDemo ventas;

  Future<void> tocar(WidgetTester tester, Finder objetivo) async {
    await tester.ensureVisible(objetivo);
    await tester.pumpAndSettle();
    await tester.tap(objetivo);
    await tester.pumpAndSettle();
  }

  Future<void> abrirVentas(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);

    catalogo = CatalogoDemo();
    ventas = VentasDemo(catalogo);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MainShellPage(catalogo: catalogo, ventas: ventas),
      ),
    );
    await tester.pumpAndSettle();
    await tocar(
      tester,
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Ventas'),
      ),
    );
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

  testWidgets('vender escaneando, cobrar en efectivo y ver la nota', (
    tester,
  ) async {
    await abrirVentas(tester);
    await tocar(tester, find.text('Nueva venta'));

    await pistola(tester, '7750000000038');
    await pistola(tester, '7750000000038');
    await pistola(tester, '7750000000045');
    expect(find.text('S/ 35.60'), findsOneWidget);

    await tocar(tester, find.text('Cobrar'));
    await tocar(tester, find.text('S/ 50'));
    expect(find.text('Vuelto: S/ 14.40'), findsOneWidget);
    await tocar(tester, find.text('Confirmar venta'));

    expect(find.text('NV-000001'), findsOneWidget);
    expect(find.text('S/ 14.40'), findsOneWidget);
    await tocar(tester, find.byTooltip('Cerrar'));

    expect(find.textContaining('1 venta ·'), findsOneWidget);
    expect(catalogo.producto(3).stock, 166);
    expect(tester.takeException(), isNull);
  });

  testWidgets('vender suelto y un medio quintal, fiado', (tester) async {
    await abrirVentas(tester);
    await tocar(tester, find.text('Nueva venta'));

    await tocar(tester, find.text('Buscar producto'));
    await tocar(tester, find.text('Suelto · S/ 4.20 por kg'));
    await tocar(tester, find.widgetWithText(ChoiceChip, '¼ kg'));
    expect(find.text('Salen 250 g'), findsOneWidget);
    expect(find.text('Total a cobrar: S/ 1.20'), findsOneWidget);

    await tocar(tester, find.text('Gramos'));
    await tester.enterText(find.byKey(const Key('operacion-chica')), '300');
    await tester.pumpAndSettle();
    expect(find.text('Precio: redondeado a favor del cliente'), findsOneWidget);

    await tocar(tester, find.text('Por S/'));
    expect(find.text('Salen 476 g'), findsOneWidget);
    await tocar(tester, find.text('Agregar a la venta'));

    await tocar(tester, find.text('Buscar producto'));
    await tocar(tester, find.text('½ quintal 23 kg · S/ 88.00'));
    expect(find.text('S/ 90.00'), findsOneWidget);

    await tocar(tester, find.text('Cobrar'));
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Fiado'));
    await tester.enterText(find.byKey(const Key('cobro-cliente')), 'Rosa');
    await tester.pumpAndSettle();
    await tocar(tester, find.text('Confirmar venta'));

    expect(ventas.ventas.single.pago.medio, MedioPago.fiado);
    expect(catalogo.producto(1).stock, 114.024);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no deja cobrar más de lo que hay', (tester) async {
    await abrirVentas(tester);
    await tocar(tester, find.text('Nueva venta'));
    await pistola(tester, '7750000000045');

    await tester.enterText(find.byKey(const Key('venta-cantidad-0')), '9');
    await tester.pumpAndSettle();

    expect(find.textContaining('No alcanza el stock'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Cobrar'))
          .onPressed,
      isNull,
    );

    await tocar(tester, find.byTooltip('Quitar Galleta Soda San Jorge'));
    expect(find.textContaining('El carrito está vacío'), findsOneWidget);
  });

  testWidgets('"Vender" desde un producto abre la venta con él', (
    tester,
  ) async {
    await abrirVentas(tester);
    await tocar(
      tester,
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Más'),
      ),
    );
    await tocar(tester, find.text('Productos'));
    await tocar(tester, find.text('Arroz Costeño a granel'));
    await tocar(tester, find.text('Vender'));

    await tocar(tester, find.text('Agregar a la venta'));
    await tocar(tester, find.text('Cobrar'));
    await tocar(tester, find.text('Confirmar venta'));
    await tocar(tester, find.byTooltip('Cerrar'));

    // De vuelta en el producto, ya sin ese kilo. La tarjeta del stock quedó
    // arriba, fuera de la pantalla.
    expect(catalogo.producto(1).stock, 136.5);
    await tester.drag(find.byType(ListView).last, const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(find.text('136.5 kg'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
