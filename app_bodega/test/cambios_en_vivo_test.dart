import 'package:app_bodega/core/cambios_en_vivo.dart';
import 'package:app_bodega/core/network/api_exception.dart';
import 'package:app_bodega/presentation/widgets/datos_remotos.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> montar(
    WidgetTester tester,
    Future<String> Function() cargar, {
    bool enVivo = true,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DatosRemotos<String>(
          enVivo: enVivo,
          cargar: cargar,
          builder: (_, datos, _) => Text(datos),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('con un aviso vuelve a pedir lo que muestra', (tester) async {
    var cliente = 'Rosa';
    await montar(tester, () async => cliente);
    expect(find.text('Rosa'), findsOneWidget);

    cliente = 'Rosa y Juan';
    cambiosEnVivo.avisar();
    await tester.pumpAndSettle();

    expect(find.text('Rosa y Juan'), findsOneWidget);
  });

  testWidgets('si falla, sigue viendo lo que había', (tester) async {
    var falla = false;
    await montar(tester, () async {
      if (falla) throw const ApiException('Sin internet');
      return 'Rosa';
    });

    falla = true;
    cambiosEnVivo.avisar();
    await tester.pumpAndSettle();

    expect(find.text('Rosa'), findsOneWidget);
  });

  testWidgets('en un formulario no se mueve nada', (tester) async {
    var pedidos = 0;
    await montar(tester, () async => 'pedido ${++pedidos}', enVivo: false);

    cambiosEnVivo.avisar();
    await tester.pumpAndSettle();

    expect(find.text('pedido 1'), findsOneWidget);
  });
}
