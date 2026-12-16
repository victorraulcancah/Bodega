import 'package:app_bodega/presentation/modules/modulos.dart';
import 'package:app_bodega/presentation/widgets/filtros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/servidor_falso.dart';

void main() {
  /// Deja que se vaya el aviso de abajo, que tapa los botones.
  Future<void> sinAvisos(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  Future<void> escribir(WidgetTester tester, String clave, String texto) async {
    await tester.ensureVisible(find.byKey(Key(clave)));
    await tester.enterText(find.byKey(Key(clave)), texto);
    await tester.pumpAndSettle();
  }

  Future<void> venderUnFardo(WidgetTester tester) async {
    await irA(tester, 'Ventas');
    await accion(tester, 'Nueva nota de venta');
    await pistola(tester, '7750000000021');
    await tocar(tester, find.text('Cobrar'));
  }

  testWidgets('anular una venta pide el motivo y queda marcada', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await venderUnFardo(tester);
    await tocar(tester, find.text('Confirmar venta'));

    await tocar(tester, find.text('Anular venta'));
    await tocar(tester, find.widgetWithText(FilledButton, 'Anular'));
    expect(find.text('Escribe el motivo.'), findsOneWidget);
    await tocar(tester, find.widgetWithText(ActionChip, 'Devolución'));
    await tocar(tester, find.widgetWithText(FilledButton, 'Anular'));

    expect(servidor.hechos('POST', 'ventas/1/anular').single.cuerpo, {
      'motivo': 'Devolución',
    });
    expect(find.text('ANULADA · Devolución'), findsOneWidget);
    expect(find.text('Anular venta'), findsNothing);
    await tocar(tester, find.byTooltip('Cerrar'));
    expect(find.textContaining('· Anulada'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin permiso no se ofrece anular', (tester) async {
    await abrirApp(tester, ServidorFalso(rol: 'vendedor'));
    await venderUnFardo(tester);
    await tocar(tester, find.text('Confirmar venta'));

    expect(find.text('NV-000001'), findsOneWidget);
    expect(find.text('Anular venta'), findsNothing);
  });

  testWidgets('el fiado se anota a un cliente guardado', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await venderUnFardo(tester);
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Fiado'));
    await tocar(tester, find.text('Elegir cliente guardado'));
    await tocar(tester, find.text('Rosa Quispe'));
    await tocar(tester, find.text('Confirmar venta'));

    final cuerpo = servidor.hechos('POST', 'ventas').single.cuerpo!;
    expect(cuerpo['cliente_id'], 1);
    expect(cuerpo['cliente'], 'Rosa Quispe');
    expect(tester.takeException(), isNull);
  });

  testWidgets('las compras se ven y se anulan', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Compras');
    await accion(tester, 'Ver resumen');
    expect(find.text('Comprado'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(TarjetasInfo),
        matching: find.text('S/ 185.00'),
      ),
      findsOneWidget,
    );
    await cerrarHoja(tester);

    await tocar(tester, find.text('Distribuidora Sur'));
    expect(find.textContaining('faltan S/ 185.00'), findsOneWidget);
    await tocar(tester, find.text('Anular compra'));
    await escribir(tester, 'motivo', 'Llegó mal');
    await tocar(tester, find.widgetWithText(FilledButton, 'Anular'));

    expect(find.text('ANULADA · Llegó mal'), findsOneWidget);
    await tocar(tester, find.byTooltip('Cerrar'));
    await accion(tester, 'Ver resumen');
    expect(find.text('S/ 0.00'), findsOneWidget);
    await cerrarHoja(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('una compra al crédito dice a quién y para cuándo', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Compras');
    await accion(tester, 'Registrar compra');
    await pistola(tester, '7750000000021');
    await tocar(tester, find.text('Proveedor (opcional)'));
    await tocar(tester, find.text('Distribuidora Sur').last);
    await tocar(tester, find.byKey(const Key('pago-medio-0')));
    await tocar(tester, find.text('Al crédito').last);
    await tocar(tester, find.text('Pagar en 30 días'));
    await tocar(tester, find.text('Confirmar compra'));

    final cuerpo = servidor.hechos('POST', 'compras').single.cuerpo!;
    expect(cuerpo['proveedor_id'], 2);
    expect(cuerpo['credito'], isTrue);
    expect(cuerpo['vence'], isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('crear, cambiar y borrar un cliente', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Clientes');

    await accion(tester, 'Nuevo cliente');
    await escribir(tester, 'contacto-nombre', 'Pedro');
    await tocar(tester, find.text('Guardar'));
    expect(
      servidor.hechos('POST', 'clientes').single.cuerpo,
      containsPair('nombre', 'Pedro'),
    );

    await tocar(tester, find.text('Pedro'));
    await escribir(tester, 'contacto-telefono', '999111222');
    await tocar(tester, find.text('Guardar'));
    expect(find.text('999111222'), findsOneWidget);

    await tocar(tester, find.text('Pedro'));
    await tocar(tester, find.text('Eliminar'));
    await tocar(tester, find.widgetWithText(TextButton, 'Eliminar').last);
    expect(servidor.hechos('DELETE', 'clientes/11'), hasLength(1));
    expect(find.text('Pedro'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cobrar parte de un fiado y anular el cobro', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Cuentas por cobrar');
    await accion(tester, 'Ver resumen');
    expect(find.text('Te deben'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(TarjetasInfo),
        matching: find.text('S/ 30.00'),
      ),
      findsOneWidget,
    );
    await cerrarHoja(tester);

    await tocar(tester, find.text('Rosa Quispe'));
    await tocar(tester, find.widgetWithText(FilledButton, 'Registrar cobro'));
    await escribir(tester, 'abono-monto', '10');
    await tocar(tester, find.text('Guardar cobro'));

    final cobro = servidor.hechos('POST', 'cuentas-por-cobrar/cobros').single;
    expect(cobro.cuerpo, containsPair('contacto_id', 1));
    expect(cobro.cuerpo, containsPair('monto', 10));
    expect(cobro.cuerpo, containsPair('medio_pago_id', 1));
    expect(cobro.cuerpo!.containsKey('de_caja'), isFalse);
    expect(find.text('Debe S/ 20.00'), findsOneWidget);
    expect(find.text('S/ 10.00 · Efectivo'), findsOneWidget);

    await tocar(tester, find.byTooltip('Anular cobro'));
    await tocar(tester, find.widgetWithText(TextButton, 'Anular'));
    expect(servidor.hechos('POST', 'abonos/5/anular'), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('pagar a un proveedor puede salir de la caja', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Cuentas por pagar');
    await tocar(tester, find.text('Distribuidora Sur'));
    await tocar(tester, find.widgetWithText(FilledButton, 'Registrar pago'));
    expect(find.text('El dinero sale de la caja'), findsOneWidget);
    await escribir(tester, 'abono-monto', '85');
    await tocar(tester, find.text('Guardar pago'));

    expect(
      servidor.hechos('POST', 'cuentas-por-pagar/pagos').single.cuerpo,
      containsPair('de_caja', true),
    );
    expect(find.text('Debe S/ 100.00'), findsOneWidget);
  });

  testWidgets('anotar una deuda a mano', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Cuentas por pagar');
    await tocar(tester, find.text('Acciones'));
    await tocar(tester, find.byTooltip('Nueva deuda'));
    await tocar(tester, find.text('Elegir proveedor'));
    await tocar(tester, find.text('Distribuidora Sur').last);
    await escribir(tester, 'deuda-concepto', 'Balón de gas');
    await escribir(tester, 'deuda-monto', '45');
    await tocar(tester, find.text('Guardar deuda'));

    expect(servidor.hechos('POST', 'cuentas-por-pagar/deudas').single.cuerpo, {
      'proveedor_id': 2,
      'concepto': 'Balón de gas',
      'monto': 45,
    });
  });

  testWidgets('cambiar un producto conserva sus presentaciones', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Productos');
    await tocar(tester, find.text('Arroz a granel'));
    await tocar(tester, find.byTooltip('Editar producto'));
    expect(find.text('Editar producto'), findsOneWidget);

    await escribir(tester, 'producto-precio', '4.5');
    await tocar(tester, find.text('Saco 50 kg'));
    await escribir(tester, 'presentacion-precio', '190');
    await tocar(tester, find.widgetWithText(FilledButton, 'Guardar'));
    await tocar(tester, find.text('Guardar producto'));

    final cuerpo = servidor.hechos('PUT', 'productos/1').single.cuerpo!;
    final presentaciones = {
      for (final p in (cuerpo['presentaciones'] as List).cast<Map>())
        p['id']: p['precio_venta'],
    };
    // Las tres siguen siendo las mismas, con sus precios nuevos.
    expect(presentaciones, {12: 4.5, 11: 1.2, 13: 190});
    expect(tester.takeException(), isNull);
  });

  testWidgets('ajustar el stock y eliminar un producto', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Productos');
    await tocar(tester, find.text('Arroz bolsa 5 kg'));

    await tocar(tester, find.text('Ajustar stock'));
    await escribir(tester, 'ajuste-stock', '0');
    await tocar(tester, find.widgetWithText(ActionChip, 'Conteo'));
    await tocar(tester, find.text('Guardar ajuste'));
    expect(servidor.hechos('POST', 'productos/2/ajustes').single.cuerpo, {
      'stock': 0,
      'motivo': 'Conteo',
    });

    await tocar(tester, find.byTooltip('Eliminar producto'));
    await tocar(tester, find.widgetWithText(TextButton, 'Eliminar'));
    expect(servidor.hechos('DELETE', 'productos/2'), hasLength(1));
    expect(find.text('Arroz bolsa 5 kg'), findsNothing);
    expect(find.text('Arroz bolsa 5 kg eliminado.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('categorías: renombrar y ver por qué no se borra', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Productos');
    await tocar(tester, find.text('Acciones'));
    await tocar(tester, find.byTooltip('Categorías y marcas'));

    await tocar(tester, find.text('Abarrotes'));
    await tocar(tester, find.text('Eliminar'));
    await tocar(tester, find.widgetWithText(TextButton, 'Eliminar').last);
    expect(find.text('Hay productos que la usan.'), findsOneWidget);

    await escribir(tester, 'clasificacion-nombre', 'Granos');
    await tocar(tester, find.text('Guardar'));
    expect(servidor.hechos('PUT', 'clasificaciones/1').single.cuerpo, {
      'nombre': 'Granos',
    });
  });

  testWidgets('cambiar un precio desde la lista', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Lista de precios');
    await tocar(tester, find.text('S/ 24.90'));
    await escribir(tester, 'precio-nuevo', '26');
    await tocar(tester, find.text('Guardar precio'));

    expect(servidor.hechos('PUT', 'presentaciones/21/precio').single.cuerpo, {
      'precio_venta': 26,
    });
    expect(find.text('S/ 26.00'), findsOneWidget);
  });

  testWidgets('almacén, kardex y ganancias muestran lo del servidor', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);

    await irA(tester, 'Almacén');
    await accion(tester, 'Ver resumen');
    expect(find.text('S/ 1,267.75'), findsOneWidget);
    await cerrarHoja(tester);

    await irA(tester, 'Kardex');
    expect(find.textContaining('Se malogró'), findsOneWidget);
    expect(find.textContaining('−2 kg'), findsOneWidget);

    await irA(tester, 'Ganancias');
    expect(find.text('S/ 25.21'), findsWidgets);
    await filtrar(
      tester,
      () => tocar(tester, find.widgetWithText(ChoiceChip, 'Hoy')),
    );
    expect(servidor.hechos('GET', 'reportes/ganancias'), hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('anular un egreso de caja y borrar un medio de pago', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Caja');
    await tocar(
      tester,
      find.widgetWithText(FloatingActionButton, 'Abrir caja'),
    );
    await escribir(tester, 'caja-monto', '50');
    await tocar(tester, find.widgetWithText(FilledButton, 'Abrir caja'));
    await sinAvisos(tester);
    await accion(tester, 'Registrar egreso');
    await escribir(tester, 'caja-monto', '10');
    await tocar(tester, find.text('Servicios'));
    await tocar(tester, find.text('Guardar'));

    await tocar(tester, find.widgetWithText(ListTile, 'Servicios'));
    await tocar(tester, find.widgetWithText(TextButton, 'Anular'));
    expect(servidor.hechos('POST', 'caja/movimientos/1/anular'), hasLength(1));
    expect(find.textContaining('Anulado'), findsOneWidget);

    await irA(tester, 'Métodos de pago');
    await tocar(tester, find.text('Yape'));
    await tocar(tester, find.text('Eliminar método'));
    await tocar(tester, find.widgetWithText(TextButton, 'Eliminar'));
    expect(servidor.hechos('DELETE', 'medios-pago/2'), hasLength(1));
    expect(find.text('Yape'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('todos los módulos caben con letra grande en un teléfono chico', (
    tester,
  ) async {
    await abrirApp(
      tester,
      ServidorFalso(),
      tamano: const Size(320, 640),
      letra: 1.4,
    );

    for (final modulo in modulosApp) {
      await irA(
        tester,
        modulo.corto != null && enLaBarra(modulo.corto!).evaluate().isNotEmpty
            ? modulo.corto!
            : modulo.titulo,
      );
      expect(tester.takeException(), isNull, reason: modulo.slug);
    }
  });
}
