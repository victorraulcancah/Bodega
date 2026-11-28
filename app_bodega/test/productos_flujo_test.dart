import 'package:app_bodega/main.dart';
import 'package:app_bodega/presentation/components/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> abrirProductos(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Más'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Productos'));
    await tester.tap(find.text('Productos'));
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, Finder objetivo) async {
    await tester.ensureVisible(objetivo);
    await tester.pumpAndSettle();
    await tester.tap(objetivo);
    await tester.pumpAndSettle();
  }

  testWidgets('crear un producto desde un ejemplo y comprar un saco', (
    tester,
  ) async {
    await abrirProductos(tester);

    await tocar(tester, find.text('Acciones'));
    await tocar(tester, find.byTooltip('Nuevo producto'));
    await tocar(tester, find.text('Saco → kilo'));
    await tocar(tester, find.text('Guardar producto'));

    await tester.scrollUntilVisible(
      find.text('Azúcar rubia a granel'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tocar(tester, find.text('Azúcar rubia a granel'));
    expect(find.text('0 kg'), findsWidgets);

    await tocar(tester, find.text('Comprar'));
    await tester.enterText(find.byKey(const Key('operacion-cantidad')), '2');
    await tester.enterText(find.byKey(const Key('operacion-monto')), '280');
    await tester.pumpAndSettle();
    expect(find.text('Entran 100 kg'), findsOneWidget);
    expect(find.text('Costo promedio: S/ 2.80 por kg'), findsOneWidget);

    await tocar(tester, find.text('Guardar compra'));
    // La tarjeta del stock quedó arriba, fuera de la pantalla.
    await tester.drag(find.byType(ListView).last, const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(find.text('100 kg'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('vender por kilo avisa si no alcanza el stock', (tester) async {
    await abrirProductos(tester);
    await tocar(tester, find.text('Arroz Costeño a granel'));
    await tocar(tester, find.text('Vender'));

    await tester.enterText(find.byKey(const Key('operacion-cantidad')), '500');
    await tester.pumpAndSettle();

    expect(find.textContaining('No alcanza el stock'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Agregar a la venta'),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('agregar una presentación propone su nombre', (tester) async {
    await abrirProductos(tester);
    await tocar(tester, find.text('Acciones'));
    await tocar(tester, find.byTooltip('Nuevo producto'));
    await tocar(tester, find.text('Kilo'));
    await tocar(tester, find.text('Agregar presentación'));

    await tocar(tester, find.widgetWithText(ChoiceChip, 'Saco'));
    await tester.enterText(find.byKey(const Key('presentacion-factor')), '50');
    await tester.enterText(find.byKey(const Key('presentacion-precio')), '180');
    await tester.pumpAndSettle();
    await tocar(tester, find.widgetWithText(FilledButton, 'Agregar'));

    expect(find.text('Saco 50 kg'), findsOneWidget);
    expect(find.byType(AppCampoSeleccion), findsNWidgets(4));
    expect(tester.takeException(), isNull);
  });
}
