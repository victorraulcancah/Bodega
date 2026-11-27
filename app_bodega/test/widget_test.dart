import 'package:app_bodega/main.dart';
import 'package:app_bodega/presentation/components/components.dart';
import 'package:app_bodega/presentation/modules/modulos.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// Pantalla del tamaño de un celular o de una tablet.
  Future<void> abrirApp(WidgetTester tester, Size tamano) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = tamano;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
  }

  const celular = Size(360, 740);

  Finder enLaBarra(String texto) => find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(texto),
  );

  testWidgets('en celular la barra muestra cuatro módulos y "Más"', (
    tester,
  ) async {
    await abrirApp(tester, celular);

    for (final nombre in ['Ventas', 'Almacén', 'Kardex', 'Precios', 'Más']) {
      expect(enLaBarra(nombre), findsOneWidget);
    }
    expect(enLaBarra('Caja'), findsNothing);
    // Arranca en Ventas.
    expect(find.widgetWithText(AppPageHeader, 'Ventas'), findsOneWidget);
  });

  testWidgets('"Más" lleva a los demás módulos', (tester) async {
    await abrirApp(tester, celular);

    await tester.tap(enLaBarra('Más'));
    await tester.pumpAndSettle();

    for (final nombre in [
      'Caja',
      'Cuentas por cobrar',
      'Cuentas por pagar',
      'Clientes',
      'Proveedores',
    ]) {
      expect(find.text(nombre), findsOneWidget);
    }

    await tester.scrollUntilVisible(find.text('Productos'), 100);
    await tester.tap(find.text('Productos'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppPageHeader, 'Productos'), findsOneWidget);
  });

  testWidgets('cada módulo abre sus acciones sin desbordar la pantalla', (
    tester,
  ) async {
    await abrirApp(tester, celular);

    for (var i = 0; i < modulosApp.length; i++) {
      final modulo = modulosApp[i];

      if (i < 4) {
        await tester.tap(enLaBarra(modulo.corto ?? modulo.titulo));
      } else {
        await tester.tap(enLaBarra('Más'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text(modulo.titulo), 100);
        await tester.tap(find.text(modulo.titulo));
      }
      await tester.pumpAndSettle();

      await tester.tap(find.text('Acciones'));
      await tester.pumpAndSettle();
      // La primera acción se ve; las que no caben salen al deslizar.
      expect(find.text(modulo.acciones.first.label), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text(modulo.acciones.first.label), findsNothing);
    }

    expect(tester.takeException(), isNull);
  });

  testWidgets('elegir una acción avisa que está pendiente', (tester) async {
    await abrirApp(tester, celular);

    await tester.tap(find.text('Acciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Nueva boleta'));
    await tester.pumpAndSettle();

    expect(find.text('Nueva boleta: próximamente'), findsOneWidget);
  });

  testWidgets('en tablet el riel lateral muestra todos los módulos', (
    tester,
  ) async {
    await abrirApp(tester, const Size(1000, 900));

    final riel = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(riel.destinations.length, modulosApp.length);
    expect(find.byType(NavigationBar), findsNothing);
  });
}
