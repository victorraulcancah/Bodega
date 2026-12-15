import 'package:app_bodega/presentation/components/components.dart';
import 'package:app_bodega/presentation/modules/modulos.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/servidor_falso.dart';

void main() {
  Finder encabezado(String titulo) =>
      find.widgetWithText(AppPageHeader, titulo);

  testWidgets('el dueño ve todo, incluidos usuarios y roles', (tester) async {
    await abrirApp(tester, ServidorFalso());

    for (final nombre in ['Inicio', 'Ventas', 'Compras', 'Almacén', 'Más']) {
      expect(enLaBarra(nombre), findsOneWidget);
    }
    expect(encabezado('Dashboard'), findsOneWidget);
    expect(find.text('Ganancia de hoy'), findsOneWidget);

    await tocar(tester, enLaBarra('Más'));
    for (final titulo in ['Usuarios', 'Roles y accesos', 'Perfil']) {
      await tester.scrollUntilVisible(find.text(titulo), 100);
      expect(find.text(titulo), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('cada rol ve solo sus pantallas, acciones y cifras', (
    tester,
  ) async {
    final servidor = ServidorFalso(rol: 'vendedor');
    await abrirApp(tester, servidor);

    // Cinco módulos caben en la barra, sin "Más".
    for (final nombre in ['Inicio', 'Ventas', 'Productos', 'Perfil']) {
      expect(enLaBarra(nombre), findsOneWidget);
    }
    expect(enLaBarra('Compras'), findsNothing);
    expect(enLaBarra('Más'), findsNothing);
    expect(find.text('Ventas de hoy'), findsOneWidget);
    expect(find.text('Ganancia de hoy'), findsNothing);

    await irA(tester, 'Productos');
    // Con una sola acción permitida, el botón la nombra.
    expect(find.text('Escanear código'), findsOneWidget);
    expect(find.text('Nuevo producto'), findsNothing);
    expect(servidor.hechos('GET', 'roles'), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('con un solo permiso queda ese módulo y el perfil', (
    tester,
  ) async {
    final servidor = ServidorFalso(rol: 'vendedor', permisos: {'compras.ver'});
    await abrirApp(tester, servidor);

    expect(encabezado('Compras'), findsOneWidget);
    expect(enLaBarra('Perfil'), findsOneWidget);
    // Sin acciones permitidas no hay botón "Acciones".
    expect(find.text('Acciones'), findsNothing);
    expect(servidor.hechos('GET', 'ventas'), isEmpty);
    expect(servidor.hechos('GET', 'productos'), isEmpty);
  });

  testWidgets('las tarjetas del Dashboard llevan a su módulo', (tester) async {
    await abrirApp(tester, ServidorFalso());

    await tocar(tester, find.text('Ganancia de hoy'));

    expect(encabezado('Ganancias'), findsOneWidget);
  });

  testWidgets('el Dashboard no se desborda con letra grande', (tester) async {
    await abrirApp(
      tester,
      ServidorFalso(),
      tamano: const Size(320, 640),
      letra: 1.6,
    );

    await tester.scrollUntilVisible(
      find.text('Productos más vendidos'),
      200,
      scrollable: find.byType(Scrollable).first,
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('cada módulo abre sus acciones sin desbordar la pantalla', (
    tester,
  ) async {
    await abrirApp(tester, ServidorFalso());

    for (final modulo in modulosApp) {
      await irA(
        tester,
        modulo.corto != null && enLaBarra(modulo.corto!).evaluate().isNotEmpty
            ? modulo.corto!
            : modulo.titulo,
      );
      if (modulo.acciones.isEmpty) continue;
      // La caja está cerrada: solo se puede abrir, y el botón lo dice.
      if (modulo.slug == 'caja') {
        expect(
          find.widgetWithText(FloatingActionButton, 'Abrir caja'),
          findsOneWidget,
        );
        expect(find.text('Acciones'), findsNothing);
        continue;
      }
      if (modulo.acciones.length == 1) {
        // Con una sola acción, el botón la nombra directamente.
        expect(find.text(modulo.acciones.first.label), findsOneWidget);
        continue;
      }

      await tocar(tester, find.text('Acciones'));
      // La primera acción se ve; las que no caben salen al deslizar.
      // La pantalla puede tener además un botón con el mismo nombre.
      final antes = find.text(modulo.acciones.first.label).evaluate().length;
      expect(antes, greaterThan(0));

      await tocar(tester, find.byIcon(Icons.close));
      expect(
        find.text(modulo.acciones.first.label).evaluate().length,
        lessThan(antes),
      );
    }

    expect(tester.takeException(), isNull);
  });

  testWidgets('en tablet el riel lateral muestra todos los módulos', (
    tester,
  ) async {
    await abrirApp(tester, ServidorFalso(), tamano: const Size(1000, 1200));

    final riel = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(riel.destinations.length, modulosApp.length);
    expect(find.byType(NavigationBar), findsNothing);
  });
}
