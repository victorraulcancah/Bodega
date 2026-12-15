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
}
