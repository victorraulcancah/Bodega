import 'package:app_bodega/core/storage/almacen.dart';
import 'package:app_bodega/presentation/components/components.dart';
import 'package:app_bodega/presentation/modules/modulos.dart';
import 'package:app_bodega/presentation/state/control_apariencia.dart';
import 'package:app_bodega/presentation/widgets/menu_lateral.dart';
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

  testWidgets('cada quien elige: barra abajo o menú lateral', (tester) async {
    await abrirApp(tester, ServidorFalso());
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byTooltip('Abrir menú'), findsNothing);

    await usarMenuLateral(tester);
    expect(find.byType(NavigationBar), findsNothing);
    await irA(tester, 'Compras');
    expect(encabezado('Compras'), findsOneWidget);

    // Desde el propio menú se vuelve a la barra.
    await abrirMenu(tester);
    await tocar(tester, find.text('Menú abajo'));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(MenuLateral), findsNothing);
    expect(encabezado('Compras'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('en tablet el menú lateral queda a la vista', (tester) async {
    await abrirApp(tester, ServidorFalso(), tamano: const Size(1000, 1200));
    await usarMenuLateral(tester);

    expect(find.byType(MenuLateral), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byTooltip('Abrir menú'), findsNothing);
    await irA(tester, 'Compras');
    expect(encabezado('Compras'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el tema se elige, también en un teléfono chico', (tester) async {
    await abrirApp(
      tester,
      ServidorFalso(),
      tamano: const Size(320, 640),
      letra: 1.4,
    );
    ThemeMode? modo() =>
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode;
    expect(modo(), ThemeMode.system);

    await usarMenuLateral(tester);
    await abrirMenu(tester);
    await tocar(tester, find.text('Oscuro').last);
    expect(modo(), ThemeMode.dark);
    await tocar(tester, find.text('Claro').last);
    expect(modo(), ThemeMode.light);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desde el perfil del encabezado se cierra la sesión', (
    tester,
  ) async {
    await abrirApp(tester, ServidorFalso());

    await tocar(tester, find.byType(CircleAvatar));
    await tocar(tester, find.text('Cerrar sesión'));
    await tocar(tester, find.text('Salir'));

    expect(find.byType(CircleAvatar), findsNothing);
    expect(find.text('Ganancia de hoy'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('lo elegido se recuerda al volver a abrir la app', () async {
    final almacen = _Memoria();
    ControlApariencia(almacen)
      ..elegirMenu(lateral: true)
      ..elegirTema(ThemeMode.dark);

    final otra = ControlApariencia(almacen);
    await otra.restaurar();

    expect(otra.menuLateral, isTrue);
    expect(otra.tema, ThemeMode.dark);
  });
}

class _Memoria implements Almacen {
  final _datos = <String, String?>{};

  @override
  Future<String?> leer(String clave) async => _datos[clave];

  @override
  Future<void> guardar(String clave, String? valor) async =>
      _datos[clave] = valor;
}
