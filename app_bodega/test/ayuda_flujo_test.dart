import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/servidor_falso.dart';

void main() {
  Future<void> pedirGuia(WidgetTester tester) async {
    await tocar(tester, find.byTooltip('Ayuda'));
    await tocar(tester, find.text('Crear un producto'));
    await tocar(tester, find.text('Muéstrame'));
  }

  testWidgets('"Muéstrame" lleva paso a paso hasta crear un producto', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);

    await pedirGuia(tester);
    expect(find.text('Paso 1 de 6'), findsOneWidget);
    expect(find.text('Toca Acciones'), findsOneWidget);

    await tocar(tester, find.text('Acciones'));
    expect(find.text('Toca Nuevo producto'), findsOneWidget);

    await tocar(tester, find.byTooltip('Nuevo producto'));
    expect(find.text('Escribe el nombre'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('producto-nombre')),
      'Aceite vegetal',
    );

    await tocar(tester, find.text('Siguiente'));
    expect(find.text('Elige la categoría'), findsOneWidget);
    await tocar(tester, find.text('Categoría'));
    // Con la lista abierta, la guía se quita de en medio.
    expect(find.text('Paso 4 de 6'), findsNothing);
    await tocar(tester, find.text('Abarrotes').last);

    expect(find.text('Paso 4 de 6'), findsOneWidget);
    await tocar(tester, find.text('Siguiente'));
    expect(find.text('Pon a cuánto lo vendes'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('producto-precio')), '10.50');

    await tocar(tester, find.text('Siguiente'));
    expect(find.text('Toca Guardar producto'), findsOneWidget);
    await tocar(tester, find.text('Guardar producto'));

    expect(servidor.productos.last['nombre'], 'Aceite vegetal');
    expect(find.text('¡Listo!'), findsOneWidget);
    await tocar(tester, find.text('Entendido'));
    expect(find.text('¡Listo!'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('se puede salir de la guía a la mitad', (tester) async {
    await abrirApp(tester, ServidorFalso());

    await pedirGuia(tester);
    await tocar(tester, find.text('Salir de la guía'));

    expect(find.text('Paso 1 de 6'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('si cierra el formulario, la guía vuelve al primer paso', (
    tester,
  ) async {
    await abrirApp(tester, ServidorFalso());

    await pedirGuia(tester);
    await tocar(tester, find.text('Acciones'));
    await tocar(tester, find.byTooltip('Nuevo producto'));
    expect(find.text('Paso 3 de 6'), findsOneWidget);

    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();

    expect(find.text('Paso 1 de 6'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el buscador filtra las guías', (tester) async {
    await abrirApp(tester, ServidorFalso());
    await tocar(tester, find.byTooltip('Ayuda'));

    await tester.enterText(find.byKey(const Key('ayuda-buscar')), 'articulo');
    await tester.pumpAndSettle();
    expect(find.text('Crear un producto'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('ayuda-buscar')), 'zzzz');
    await tester.pumpAndSettle();
    expect(find.text('Todavía no hay una guía para eso.'), findsOneWidget);
  });

  testWidgets('cada quien ve solo lo que puede preguntar', (tester) async {
    await abrirApp(
      tester,
      ServidorFalso(rol: 'vendedor', permisos: {'ventas.ver'}),
    );
    await tocar(tester, find.byTooltip('Ayuda'));

    expect(find.text('¿Cuánto vendí un día?'), findsOneWidget);
    expect(find.text('¿Cuánto hay en caja?'), findsNothing);
    expect(find.text('¿Cuánto me debe un cliente?'), findsNothing);
    expect(find.text('Cómo se hace'), findsNothing);
  });

  Future<void> preguntar(WidgetTester tester, String pregunta) async {
    await tocar(tester, find.byTooltip('Ayuda'));
    await tocar(tester, find.text('Consultar'));
    await tocar(tester, find.text(pregunta));
  }

  Map<String, dynamic> venta() => {
    'id': 3,
    'numero_completo': 'NV-000003',
    'fecha': '2026-12-10 10:20:00',
    'medio_pago': {'id': 3, 'nombre': 'Fiado', 'tipo': 'credito'},
    'recibido': null,
    'vuelto': 0,
    'cliente': 'Rosa Quispe',
    'comprobante': null,
    'total': 39.6,
    'ganancia': null,
    'lineas': [
      {
        'id': 1,
        'tipo': 'venta',
        'fecha': '2026-12-10 10:20:00',
        'producto': 'Azúcar rubia',
        'presentacion': 'Kilo',
        'cantidad': 5,
        'unidades_base': 5,
        'importe': 21,
        'ganancia': null,
        'stock_resultante': 20,
      },
    ],
  };

  testWidgets('dice qué compró un cliente en un día', (tester) async {
    final servidor = ServidorFalso();
    servidor.ventas.add(venta());
    await abrirApp(tester, servidor);

    await preguntar(tester, '¿Qué compró un cliente?');
    await tocar(tester, find.text('Elegir cliente'));
    await tocar(tester, find.text('Rosa Quispe').last);

    expect(find.text('Rosa Quispe compró S/ 39.60 en 1 venta'), findsOneWidget);
    expect(find.text('5 × Azúcar rubia (Kilo): S/ 21.00'), findsOneWidget);

    await tocar(tester, find.text('Ayer'));
    final ayer = DateTime.now().subtract(const Duration(days: 1));
    expect(
      servidor.pedidos.last.consulta['fecha'],
      '${ayer.year}-${ayer.month.toString().padLeft(2, '0')}-'
      '${ayer.day.toString().padLeft(2, '0')}',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('si no compró nada, lo dice', (tester) async {
    await abrirApp(tester, ServidorFalso());

    await preguntar(tester, '¿Qué compró un cliente?');
    await tocar(tester, find.text('Elegir cliente'));
    await tocar(tester, find.text('Rosa Quispe').last);

    expect(find.text('Rosa Quispe no compró nada hoy.'), findsOneWidget);
  });

  testWidgets('con el servidor sin actualizar, lo explica', (tester) async {
    final servidor = ServidorFalso();
    servidor.respuestas['GET ventas/de-cliente/1'] = (_) =>
        json({'message': 'Not Found'}, 404);
    await abrirApp(tester, servidor);

    await preguntar(tester, '¿Qué compró un cliente?');
    await tocar(tester, find.text('Elegir cliente'));
    await tocar(tester, find.text('Rosa Quispe').last);

    expect(
      find.text('Esta consulta estará lista cuando se actualice el servidor.'),
      findsOneWidget,
    );
  });

  testWidgets('dice cuánto debe un cliente', (tester) async {
    await abrirApp(tester, ServidorFalso());

    await preguntar(tester, '¿Cuánto me debe un cliente?');
    await tocar(tester, find.text('Elegir cliente'));
    await tocar(tester, find.text('Rosa Quispe').last);

    expect(find.text('Rosa Quispe te debe S/ 30.00'), findsOneWidget);
  });

  testWidgets('dice cuánto se vendió', (tester) async {
    final servidor = ServidorFalso();
    servidor.ventas.add(venta());
    await abrirApp(tester, servidor);

    await preguntar(tester, '¿Cuánto vendí un día?');

    expect(find.text('Vendiste S/ 39.60 en 1 venta'), findsOneWidget);
  });

  testWidgets('dice cuánto hay de un producto y a cuánto está', (tester) async {
    await abrirApp(tester, ServidorFalso());

    await preguntar(tester, '¿Cuánto hay de un producto y a cuánto está?');
    await tester.enterText(
      find.byKey(const Key('consulta-producto')),
      'granel',
    );
    await tester.pumpAndSettle();

    expect(find.text('Arroz a granel'), findsOneWidget);
    expect(find.text('Hay: 2 × Saco 50 kg + 37.5 kg'), findsOneWidget);
    expect(find.text('Kilo: S/ 4.20'), findsOneWidget);
  });

  testWidgets('dice si la caja está cerrada', (tester) async {
    await abrirApp(tester, ServidorFalso());

    await preguntar(tester, '¿Cuánto hay en caja?');

    expect(find.text('La caja está cerrada.'), findsOneWidget);
  });
}
