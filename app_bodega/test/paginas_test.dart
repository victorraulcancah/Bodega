import 'package:app_bodega/core/network/api_exception.dart';
import 'package:app_bodega/core/paginas.dart';
import 'package:app_bodega/presentation/widgets/paginas.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Una lista de [total] números que llega por páginas.
class _Servidor {
  int total;
  final pedidas = <int>[];
  bool falla = false;

  _Servidor(this.total);

  Future<List<int>> pedir(int pagina) async {
    pedidas.add(pagina);
    if (falla) throw const ApiException('Sin conexión.');
    final desde = (pagina - 1) * filasPorPagina;
    return [
      for (var i = desde; i < total && i < desde + filasPorPagina; i++) i,
    ];
  }
}

Widget _pantalla(_Servidor servidor, {bool todo = false}) => MaterialApp(
  home: Scaffold(
    body: DatosPorPaginas<int>(
      pedir: servidor.pedir,
      id: (n) => n,
      todo: todo,
      builder: (context, datos, recargar, pie) => ListView(
        children: [
          Text('hay ${datos.length}'),
          for (final n in datos) ListTile(title: Text('fila $n')),
          ?pie,
        ],
      ),
    ),
  ),
);

Future<void> _bajar(WidgetTester tester) async {
  await tester.drag(find.byType(ListView), const Offset(0, -4000));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('pide las demás páginas a medida que se baja', (tester) async {
    final servidor = _Servidor(120);
    await tester.pumpWidget(_pantalla(servidor));
    await tester.pumpAndSettle();

    expect(servidor.pedidas, [1]);

    for (var i = 0; i < 6; i++) {
      await _bajar(tester);
    }

    // Tres páginas y ni una más: la última venía incompleta.
    expect(servidor.pedidas, [1, 2, 3]);
    expect(find.text('fila 119'), findsOneWidget);
  });

  testWidgets('al buscar trae todas sin esperar el scroll', (tester) async {
    final servidor = _Servidor(120);
    await tester.pumpWidget(_pantalla(servidor, todo: true));
    await tester.pumpAndSettle();

    expect(servidor.pedidas, [1, 2, 3]);
    expect(find.text('hay 120'), findsOneWidget);
  });

  testWidgets('si falla al pedir más, deja lo que había y reintenta', (
    tester,
  ) async {
    final servidor = _Servidor(60);
    await tester.pumpWidget(_pantalla(servidor));
    await tester.pumpAndSettle();

    servidor.falla = true;
    await _bajar(tester);
    await _bajar(tester);

    // No insiste solo.
    expect(servidor.pedidas, [1, 2]);
    expect(find.text('fila 49'), findsOneWidget);

    servidor.falla = false;
    await tester.tap(find.text('No se pudo cargar más. Reintentar'));
    await tester.pumpAndSettle();
    await _bajar(tester);

    expect(find.text('fila 59'), findsOneWidget);
  });
}
