import 'package:app_bodega/presentation/utils/visor_pdf.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/servidor_falso.dart';

void main() {
  /// El visor no corre en las pruebas: se anota lo que abriría.
  List<String> visor() {
    final original = VisorPdf.abrir;
    addTearDown(() => VisorPdf.abrir = original);
    final abiertos = <String>[];
    VisorPdf.abrir = (_, _, nombre) async => abiertos.add(nombre);
    return abiertos;
  }

  Future<void> escribir(WidgetTester tester, String clave, String texto) async {
    await tester.ensureVisible(find.byKey(Key(clave)));
    await tester.enterText(find.byKey(Key(clave)), texto);
    await tester.pumpAndSettle();
  }

  testWidgets('la lista filtra y abre cada comprobante', (tester) async {
    final abiertos = visor();
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Comprobantes');

    expect(find.text('Boleta B001-7'), findsOneWidget);
    expect(find.text('Factura F001-3'), findsOneWidget);
    const porEnviar = 'Solo los que faltan enviar a SUNAT';
    await filtrar(tester, () => tocar(tester, find.text(porEnviar)));
    expect(find.text('Boleta B001-7'), findsNothing);
    expect(find.text('Factura F001-3'), findsOneWidget);
    await filtrar(tester, () => tocar(tester, find.text(porEnviar)));

    await filtrar(
      tester,
      () => tocar(tester, find.widgetWithText(ChoiceChip, 'Boleta')),
    );
    expect(
      servidor.hechos('GET', 'comprobantes').last.consulta['tipo'],
      'boleta',
    );

    await tocar(tester, find.text('Boleta B001-7'));
    expect(find.text('Aceptado por SUNAT'), findsOneWidget);
    expect(find.textContaining('Arroz a granel'), findsOneWidget);
    expect(find.text('Exonerado'), findsOneWidget);
    await tocar(tester, find.text('A4'));
    expect(abiertos, ['B001-7-a4.pdf']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reenviar el que no llegó a SUNAT', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Comprobantes');
    await tocar(tester, find.text('Factura F001-3'));

    expect(find.text('Nota de débito'), findsNothing);
    await tocar(tester, find.text('Enviar de nuevo a SUNAT'));
    expect(servidor.hechos('POST', 'comprobantes/3/enviar'), hasLength(1));
    expect(find.text('Aceptado por SUNAT'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('emitir una nota de débito', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Comprobantes');
    await tocar(tester, find.text('Boleta B001-7'));

    await tocar(tester, find.text('Nota de débito'));
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Intereses por mora'));
    await escribir(tester, 'debito-descripcion', 'Mora de un mes');
    await escribir(tester, 'debito-monto', '5');
    await tocar(tester, find.text('Emitir nota de débito'));

    final nota = servidor.hechos('POST', 'notas').single.cuerpo!;
    expect(nota['tipo'], 'nota_debito');
    expect(nota['comprobante_id'], 7);
    expect(nota['motivo_codigo'], '01');
    expect(nota['detalles'], [
      {'descripcion': 'Mora de un mes', 'cantidad': 1, 'precio': 5},
    ]);
    expect(find.text('Nota de débito BD01-1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('anular desde el comprobante anula su venta', (tester) async {
    final servidor = ServidorFalso();
    servidor.ventas.add({
      'id': 4,
      'numero_completo': 'NV-000004',
      'fecha': '2026-11-28 10:00:00',
      'medio_pago': {'id': 1, 'nombre': 'Efectivo', 'tipo': 'efectivo'},
      'total': 34,
      'lineas': <Object>[],
    });
    await abrirApp(tester, servidor);
    await irA(tester, 'Comprobantes');
    await tocar(tester, find.text('Boleta B001-7'));

    await tocar(tester, find.text('Anular la venta'));
    await escribir(tester, 'motivo', 'Devolvió todo');
    await tocar(tester, find.widgetWithText(FilledButton, 'Anular'));

    expect(servidor.hechos('POST', 'ventas/4/anular').single.cuerpo, {
      'motivo': 'Devolvió todo',
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('la nota de venta se imprime', (tester) async {
    final abiertos = visor();
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Ventas');
    await tocar(tester, find.text('Nueva venta'));
    await pistola(tester, '7750000000021');
    await tocar(tester, find.text('Cobrar'));
    await tocar(tester, find.text('Confirmar venta'));

    await tocar(tester, find.text('Ticket'));
    expect(abiertos, ['NV-000001-ticket.pdf']);
    expect(servidor.hechos('GET', 'ventas/1/pdf').single.consulta, {
      'formato': 'ticket',
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('el producto dice cómo se declara su IGV', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Productos');
    await tocar(tester, find.text('Arroz a granel'));
    await tocar(tester, find.byTooltip('Editar producto'));
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Exonerado'));
    await tocar(tester, find.text('Guardar producto'));

    expect(
      servidor.hechos('PUT', 'productos/1').single.cuerpo,
      containsPair('tipo_igv', 'exonerado'),
    );
    expect(tester.takeException(), isNull);
  });
}
