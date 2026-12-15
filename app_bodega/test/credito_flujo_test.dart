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
}
