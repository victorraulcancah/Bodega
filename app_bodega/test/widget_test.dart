import 'package:app_bodega/main.dart';
import 'package:app_bodega/presentation/components/components.dart';
import 'package:app_bodega/presentation/modules/modulos.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// Pantalla del tamaño de un celular o de una tablet.
  Future<void> abrirApp(
    WidgetTester tester,
    Size tamano, {
    double letra = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = tamano;
    tester.platformDispatcher.textScaleFactorTestValue = letra;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
  }

  const celular = Size(360, 740);

  Finder enLaBarra(String texto) => find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(texto),
  );

  Finder encabezado(String titulo) =>
      find.widgetWithText(AppPageHeader, titulo);

  Future<void> abrirDesdeMas(WidgetTester tester, String titulo) async {
    await tester.tap(enLaBarra('Más'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text(titulo), 100);
    await tester.ensureVisible(find.text(titulo));
    await tester.pumpAndSettle();
    await tester.tap(find.text(titulo));
    await tester.pumpAndSettle();
  }

  testWidgets('arranca en el Dashboard con la barra de navegación', (
    tester,
  ) async {
    await abrirApp(tester, celular);

    for (final nombre in ['Inicio', 'Ventas', 'Compras', 'Almacén', 'Más']) {
      expect(enLaBarra(nombre), findsOneWidget);
    }
    expect(encabezado('Dashboard'), findsOneWidget);
    expect(find.text('Ventas de hoy'), findsOneWidget);
    expect(find.text('Ganancia de hoy'), findsOneWidget);
  });

  testWidgets('las tarjetas del Dashboard llevan a su módulo', (tester) async {
    await abrirApp(tester, celular);

    await tester.tap(find.text('Ganancia de hoy'));
    await tester.pumpAndSettle();

    expect(encabezado('Ganancias'), findsOneWidget);
  });

  testWidgets('el Dashboard no se desborda con letra grande', (tester) async {
    await abrirApp(tester, const Size(320, 640), letra: 1.6);

    await tester.scrollUntilVisible(
      find.text('Productos más vendidos'),
      200,
      scrollable: find.byType(Scrollable).first,
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('Ventas ofrece nota de venta y Compras registrar compra', (
    tester,
  ) async {
    await abrirApp(tester, celular);

    Future<void> elegir(String modulo, String accion) async {
      await tester.tap(enLaBarra(modulo));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Acciones'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(accion));
      await tester.pumpAndSettle();
    }

    await elegir('Ventas', 'Nueva boleta');
    expect(find.text('Nueva boleta: próximamente'), findsOneWidget);

    await elegir('Ventas', 'Nueva nota de venta');
    expect(find.text('Nueva venta'), findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();

    await elegir('Compras', 'Registrar compra');
    expect(find.text('Recibir mercadería'), findsOneWidget);
  });

  testWidgets('"Más" lleva a los demás módulos', (tester) async {
    await abrirApp(tester, celular);

    for (final titulo in ['Kardex', 'Caja', 'Ganancias', 'Productos']) {
      await abrirDesdeMas(tester, titulo);

      expect(encabezado(titulo), findsOneWidget);
    }
  });

  testWidgets('cada módulo abre sus acciones sin desbordar la pantalla', (
    tester,
  ) async {
    await abrirApp(tester, celular);

    for (var i = 0; i < modulosApp.length; i++) {
      final modulo = modulosApp[i];

      if (i < 4) {
        await tester.tap(enLaBarra(modulo.corto ?? modulo.titulo));
        await tester.pumpAndSettle();
      } else {
        await abrirDesdeMas(tester, modulo.titulo);
      }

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

  testWidgets('en tablet el riel lateral muestra todos los módulos', (
    tester,
  ) async {
    await abrirApp(tester, const Size(1000, 1200));

    final riel = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(riel.destinations.length, modulosApp.length);
    expect(find.byType(NavigationBar), findsNothing);
  });
}
