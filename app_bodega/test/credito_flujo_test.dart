import 'package:app_bodega/domain/entities/sesion.dart';
import 'package:app_bodega/presentation/modules/app_modulo.dart';
import 'package:app_bodega/presentation/modules/modulos.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/servidor_falso.dart';

void main() {
  testWidgets('el cliente deja un anticipo y se le pone línea de crédito', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Clientes');
    await tocar(tester, find.byTooltip('Estado de cuenta'));
    expect(find.text('Sin movimientos'), findsOneWidget);
    expect(find.text('Sin tope de crédito'), findsOneWidget);

    await tocar(tester, find.text('Recibir anticipo'));
    await escribirEn(tester, 'anticipo-monto', '50');
    await tocar(tester, find.text('Guardar anticipo'));
    final anticipo = servidor.hechos('POST', 'clientes/1/anticipos').single;
    expect(anticipo.cuerpo!['monto'], 50);
    expect(find.text('Tiene a favor'), findsOneWidget);
    expect(find.text('Anticipo (Efectivo)'), findsOneWidget);
    expect(find.text('Devolver'), findsOneWidget);

    await tocar(tester, find.text('Línea de crédito'));
    await escribirEn(tester, 'linea-limite', '100');
    await tocar(tester, find.text('Guardar línea'));
    expect(
      find.text('Línea de S/ 100.00 · disponible S/ 150.00'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('la cabecera muestra quién ingresó y lleva a su perfil', (
    tester,
  ) async {
    await abrirApp(tester, ServidorFalso());
    await irA(tester, 'Compras');
    final perfil = find.byType(CircleAvatar);
    expect(perfil, findsOneWidget);

    await tocar(tester, perfil);
    await tocar(tester, find.text('Ver perfil'));
    expect(find.text('Nombre'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('en Estado de cuenta se elige al cliente y se filtra', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Estado de cuenta');

    expect(find.text('Debe S/ 30.00'), findsOneWidget);
    await tocar(tester, find.widgetWithText(ChoiceChip, 'A favor'));
    expect(find.text('Nadie coincide'), findsOneWidget);
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Deben'));
    await tocar(tester, find.text('Rosa Quispe'));

    expect(find.text('Recibir anticipo'), findsOneWidget);
    expect(find.text('Línea de crédito'), findsOneWidget);
    expect(servidor.hechos('GET', 'clientes/1/estado-de-cuenta'), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('en Clientes, Acciones deja anticipos y pone línea de crédito', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Clientes');

    await tocar(tester, find.text('Acciones'));
    expect(find.byTooltip('Recibir anticipo'), findsOneWidget);
    await tocar(tester, find.byTooltip('Línea de crédito'));
    await tocar(tester, find.text('Rosa Quispe').last);
    await escribirEn(tester, 'linea-limite', '80');
    await tocar(tester, find.text('Guardar línea'));
    expect(servidor.hechos('PUT', 'clientes/1/linea-de-credito'), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('un plan sin crédito esconde estados de cuenta y anticipos', (
    tester,
  ) async {
    await abrirApp(tester, ServidorFalso(funciones: []));

    await irA(tester, 'Clientes');

    expect(find.byTooltip('Estado de cuenta'), findsNothing);
    // Queda una sola acción: "Nuevo cliente" como botón, sin la lista.
    expect(find.text('Nuevo cliente'), findsOneWidget);
    expect(find.text('Acciones'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('sin la función del plan no hay módulo de Estado de cuenta', () {
    const sin = Usuario(
      id: 1,
      nombre: 'Ana',
      email: 'a@a.com',
      rol: 'dueno',
      bodega: 'B',
      permisos: {'cuentas-por-cobrar.ver', 'clientes.ver'},
      funciones: {},
    );
    final con = Usuario(
      id: 1,
      nombre: 'Ana',
      email: 'a@a.com',
      rol: 'dueno',
      bodega: 'B',
      permisos: sin.permisos,
      funciones: const {'credito'},
    );

    expect(
      modulosPara(sin, modulosApp).map((m) => m.slug),
      isNot(contains('estado-de-cuenta')),
    );
    expect(
      modulosPara(con, modulosApp).map((m) => m.slug),
      contains('estado-de-cuenta'),
    );
  });
  testWidgets('en Perfil se ve el plan y lo que se lleva usado', (
    tester,
  ) async {
    await abrirApp(tester, ServidorFalso());
    await irA(tester, 'Perfil');

    await tester.scrollUntilVisible(find.text('Tu plan: Bodega'), 200);
    expect(find.text('Tu plan: Bodega'), findsOneWidget);
    expect(find.text('2 de 4'), findsOneWidget);
    expect(find.text('400 de 400'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
