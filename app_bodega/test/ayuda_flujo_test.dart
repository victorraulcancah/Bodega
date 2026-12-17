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

  testWidgets('al abrir saluda y sugiere qué preguntar', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await tocar(tester, find.byTooltip('Ayuda'));

    expect(find.text('¡Hola! Toca una pregunta o escríbeme.'), findsOneWidget);
    expect(find.text('Ventas de hoy'), findsOneWidget);
    expect(find.text('¿Cuánto hay en caja?'), findsOneWidget);
    expect(servidor.pedidos.last.consulta['pantalla'], isNotEmpty);
  });

  testWidgets('una sugerencia se contesta y lleva a la pantalla', (
    tester,
  ) async {
    await abrirApp(tester, ServidorFalso());
    await tocar(tester, find.byTooltip('Ayuda'));

    await tocar(tester, find.text('¿Cuánto hay en caja?'));
    expect(
      find.text('La caja está cerrada.', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Abrir la caja'), findsOneWidget);

    await tocar(tester, find.text('Ir a Caja'));
    expect(find.text('Asistente'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('se puede escribir la pregunta', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await tocar(tester, find.byTooltip('Ayuda'));

    await tester.enterText(
      find.byKey(const Key('asistente-texto')),
      'precio del arroz',
    );
    await tocar(tester, find.byTooltip('Enviar'));

    expect(
      find.text('Me preguntaste: precio del arroz', findRichText: true),
      findsOneWidget,
    );
    expect(
      servidor.pedidos.last.consulta['anterior'],
      '¡Hola! Toca una pregunta o escríbeme.',
    );
  });

  testWidgets('con el servidor sin actualizar, lo explica', (tester) async {
    final servidor = ServidorFalso();
    servidor.respuestas['GET asistente'] = (_) =>
        json({'message': 'Not Found'}, 404);
    await abrirApp(tester, servidor);
    await tocar(tester, find.byTooltip('Ayuda'));

    expect(
      find.text('El asistente estará listo cuando se actualice el servidor.'),
      findsOneWidget,
    );
    expect(find.text('Reintentar'), findsOneWidget);
  });
}
