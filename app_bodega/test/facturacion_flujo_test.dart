import 'dart:convert';

import 'package:app_bodega/domain/entities/facturacion.dart';
import 'package:app_bodega/presentation/utils/selector_archivo.dart';
import 'package:app_bodega/presentation/utils/visor_pdf.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import 'support/servidor_falso.dart';

void main() {
  /// Abre el cobro de un fardo (S/ 235.00).
  Future<void> alCobro(WidgetTester tester) async {
    await irA(tester, 'Ventas');
    await accion(tester, 'Nueva nota de venta');
    await pistola(tester, '7750000000021');
    await tocar(tester, find.text('Cobrar'));
  }

  Future<void> elegir(WidgetTester tester, String chip) =>
      tocar(tester, find.widgetWithText(ChoiceChip, chip));

  Future<void> escribir(WidgetTester tester, String clave, String texto) async {
    await tester.ensureVisible(find.byKey(Key(clave)));
    await tester.enterText(find.byKey(Key(clave)), texto);
    await tester.pumpAndSettle();
  }

  bool activo(WidgetTester tester, String boton) =>
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, boton))
          .onPressed !=
      null;

  testWidgets('cobrar con boleta y ver el ticket', (tester) async {
    final original = VisorPdf.abrir;
    addTearDown(() => VisorPdf.abrir = original);
    String? abierto;
    VisorPdf.abrir = (_, _, nombre) async => abierto = nombre;

    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await alCobro(tester);
    await elegir(tester, 'Boleta');
    expect(find.textContaining('modo de pruebas'), findsOneWidget);
    await escribir(tester, 'comprobante-documento', '45678912');
    await escribir(tester, 'comprobante-nombre', 'Ana Ruiz');
    await tocar(tester, find.text('Confirmar venta'));

    expect(servidor.hechos('POST', 'ventas').single.cuerpo!['comprobante'], {
      'tipo': 'boleta',
      'cliente': {'num_doc': '45678912', 'nombre': 'Ana Ruiz'},
    });
    expect(find.text('Boleta B001-1'), findsOneWidget);
    expect(find.text('Aceptado por SUNAT'), findsOneWidget);
    expect(find.text('No es un comprobante de pago.'), findsNothing);
    expect(find.text('Emitir boleta o factura'), findsNothing);

    await tocar(tester, find.text('Ticket'));
    expect(abierto, 'B001-1-ticket.pdf');
    expect(servidor.hechos('GET', 'comprobantes/1/pdf').single.consulta, {
      'formato': 'ticket',
    });

    await tocar(tester, find.byTooltip('Cerrar'));
    expect(find.text('Boleta B001-1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la factura fiada pide RUC, razón social y plazo', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await alCobro(tester);
    await elegir(tester, 'Factura');
    await elegir(tester, 'Fiado');

    // Quien debe es el cliente de la factura: no se pide aparte.
    expect(find.byKey(const Key('cobro-cliente')), findsNothing);
    expect(find.text('Escribe el RUC del cliente.'), findsOneWidget);
    await escribir(tester, 'comprobante-documento', '20123456789');
    await escribir(tester, 'comprobante-nombre', 'Cliente SAC');
    expect(activo(tester, 'Confirmar venta'), isFalse);
    await elegir(tester, '15 días');
    await tocar(tester, find.text('Confirmar venta'));

    final cuerpo = servidor.hechos('POST', 'ventas').single.cuerpo!;
    final hoy = DateTime.now();
    expect(cuerpo.containsKey('cliente'), isFalse);
    expect(cuerpo['comprobante'], {
      'tipo': 'factura',
      'cliente': {'num_doc': '20123456789', 'nombre': 'Cliente SAC'},
      'vence': DateFormat('yyyy-MM-dd')
          .format(DateTime(hoy.year, hoy.month, hoy.day + 15)),
    });
    expect(find.text('Factura F001-1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('en la boleta fiada el nombre se pide una sola vez', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await alCobro(tester);
    await elegir(tester, 'Boleta');
    await escribir(tester, 'comprobante-nombre', 'Otro nombre');
    await elegir(tester, 'Fiado');
    expect(find.byKey(const Key('comprobante-nombre')), findsNothing);
    await escribir(tester, 'cobro-cliente', 'Rosa');
    await tocar(tester, find.text('Confirmar venta'));

    final cuerpo = servidor.hechos('POST', 'ventas').single.cuerpo!;
    expect(cuerpo['cliente'], 'Rosa');
    expect(cuerpo['comprobante'], {'tipo': 'boleta'});
  });

  testWidgets('si el servidor rechaza los datos, no se pierde lo escrito', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await alCobro(tester);
    await elegir(tester, 'Factura');
    await escribir(tester, 'comprobante-documento', '123');
    await escribir(tester, 'comprobante-nombre', 'Cliente SAC');
    servidor.respuestas['POST ventas'] = (_) =>
        invalido('cliente.num_doc', 'La factura necesita el RUC.');
    await tocar(tester, find.text('Confirmar venta'));

    expect(find.text('La factura necesita el RUC.'), findsOneWidget);
    await tocar(tester, find.text('Cobrar'));
    expect(find.widgetWithText(TextField, '123'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Cliente SAC'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('una nota de venta se convierte en boleta después', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await alCobro(tester);
    await tocar(tester, find.text('Confirmar venta'));
    expect(
      servidor.hechos('POST', 'ventas').single.cuerpo,
      isNot(contains('comprobante')),
    );
    expect(find.text('No es un comprobante de pago.'), findsOneWidget);

    await tocar(tester, find.text('Emitir boleta o factura'));
    await tocar(tester, find.text('Emitir boleta'));

    expect(servidor.hechos('POST', 'ventas/1/comprobante').single.cuerpo, {
      'comprobante': {'tipo': 'boleta'},
    });
    expect(find.text('Boleta B001-1'), findsOneWidget);
    expect(find.text('No es un comprobante de pago.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lo que no llegó a SUNAT se puede reenviar', (tester) async {
    final servidor = ServidorFalso()..estadoSunat = 'error';
    await abrirApp(tester, servidor);
    await alCobro(tester);
    await elegir(tester, 'Boleta');
    await tocar(tester, find.text('Confirmar venta'));

    expect(find.text('No llegó a SUNAT'), findsOneWidget);
    expect(find.text('Sin conexión con SUNAT.'), findsOneWidget);
    await tocar(tester, find.text('Enviar de nuevo a SUNAT'));

    expect(servidor.hechos('POST', 'comprobantes/1/enviar'), hasLength(1));
    expect(find.text('Aceptado por SUNAT'), findsOneWidget);
    expect(find.text('Enviar de nuevo a SUNAT'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin configurar SUNAT solo queda la nota de venta', (
    tester,
  ) async {
    final servidor = ServidorFalso()
      ..sinFacturacion = 'Primero configura tus datos de SUNAT.';
    await abrirApp(tester, servidor);
    await alCobro(tester);

    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Boleta'))
          .onSelected,
      isNull,
    );
    expect(find.textContaining('Primero configura'), findsOneWidget);
    await tocar(tester, find.text('Confirmar venta'));
    expect(find.text('NV-000001'), findsOneWidget);
  });

  testWidgets('quien no emite no ve las opciones', (tester) async {
    final servidor = ServidorFalso(
      rol: 'vendedor',
      permisos: {'ventas.ver', 'ventas.crear'},
    );
    await abrirApp(tester, servidor);
    await alCobro(tester);

    expect(find.widgetWithText(ChoiceChip, 'Boleta'), findsNothing);
    await tocar(tester, find.text('Confirmar venta'));
    expect(find.text('Emitir boleta o factura'), findsNothing);
    expect(servidor.hechos('GET', 'facturacion/catalogos'), isEmpty);
  });

  testWidgets('el dueño sube su firma y pone sus datos de SUNAT', (
    tester,
  ) async {
    final original = SelectorArchivo.elegir;
    addTearDown(() => SelectorArchivo.elegir = original);
    SelectorArchivo.elegir = () async =>
        ArchivoElegido('firma.pem', utf8.encode('CONTENIDO-PEM'));

    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    await irA(tester, 'Facturación SUNAT');
    expect(find.text('Falta configurar'), findsOneWidget);
    expect(servidor.hechos('GET', 'facturacion/series'), isEmpty);

    await tocar(tester, find.text('Elegir certificado .pem'));
    expect(find.text('firma.pem'), findsOneWidget);
    await escribir(tester, 'sunat-usuario', 'MODDATOS');
    await escribir(tester, 'sunat-clave', 'clave-de-prueba');
    await escribir(tester, 'sunat-ruc', '20000000001');
    await escribir(tester, 'sunat-razon', 'Bodega de prueba');
    await escribir(tester, 'sunat-direccion', 'Av. Prueba 123');
    for (final (lista, opcion) in [
      ('sunat-departamento', 'Lima'),
      ('sunat-provincia', 'Lima'),
      ('sunat-distrito', 'Miraflores'),
    ]) {
      await tocar(tester, find.byKey(Key(lista)));
      await tocar(tester, find.text(opcion).last);
    }
    await tocar(tester, find.text('Guardar datos de SUNAT'));

    final formulario =
        servidor
                .hechos('POST', 'facturacion/configuracion')
                .single
                .cuerpo!['formulario']
            as String;
    expect(formulario, contains('name="certificado"; filename="firma.pem"'));
    expect(formulario, contains('CONTENIDO-PEM'));
    expect(formulario, contains('name="clave_sol"'));
    expect(formulario, contains('beta'));
    expect(formulario, contains('150122'));
    // Lo vacío no se envía.
    expect(formulario, isNot(contains('name="nombre_comercial"')));

    expect(find.text('Listo en modo de pruebas'), findsOneWidget);
    // La clave y el archivo no se quedan en pantalla.
    expect(find.widgetWithText(TextField, 'clave-de-prueba'), findsNothing);
    expect(find.text('firma.pem'), findsNothing);

    await tocar(tester, find.text('B001 · Boleta'));
    await escribir(tester, 'serie-numero', '150');
    await tocar(tester, find.text('Guardar'));
    expect(servidor.hechos('POST', 'facturacion/series').single.cuerpo, {
      'tipo': 'boleta',
      'serie': 'B001',
      'ultimo_numero': 150,
    });
    expect(find.text('Último número: 150'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('caben en un teléfono chico con letra grande', (tester) async {
    await abrirApp(
      tester,
      ServidorFalso(),
      tamano: const Size(320, 640),
      letra: 1.4,
    );
    await alCobro(tester);
    await elegir(tester, 'Factura');
    await elegir(tester, 'Fiado');
    expect(tester.takeException(), isNull);
  });
}
