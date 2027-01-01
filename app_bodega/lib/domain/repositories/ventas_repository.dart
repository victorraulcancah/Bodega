import 'package:flutter/foundation.dart';

import '../entities/cotizacion.dart';
import '../entities/facturacion.dart';
import '../entities/lineas.dart';
import '../entities/venta.dart';

abstract class VentasRepository implements Listenable {
  /// Las de hoy, de la más reciente a la más antigua.
  List<Venta> get ventas;

  /// Los totales de hoy.
  ResumenVentas get resumen;

  bool get cargando;
  String? get error;

  Future<void> cargar();

  /// Si de las ventas de hoy quedan más por traer.
  bool get hayMas;

  Future<void> cargarMas();

  /// Cuánto se cobraría y qué saldría del stock, sin guardar nada. Con
  /// [descuento] se rebaja toda la venta.
  Future<Cotizacion> cotizar(List<LineaVenta> lineas, {Descuento? descuento});

  /// Cobra: todo o nada. Repetir la misma [referencia] no cobra dos veces.
  Future<Venta> cobrar(
    List<LineaVenta> lineas,
    Pago pago, {
    required String referencia,
    Descuento? descuento,
  });

  /// Boleta o factura de una venta que quedó como nota de venta.
  Future<Venta> facturar(int ventaId, DatosComprobante datos);

  /// Vuelve a enviar a SUNAT el comprobante pendiente de una venta.
  Future<Venta> reenviar(Venta venta);

  Future<Venta> detalle(int id);

  /// La nota de venta en PDF.
  Future<Uint8List> pdf(int ventaId, FormatoPdf formato);

  /// Devuelve stock y dinero; con comprobante emite la nota de crédito.
  Future<Venta> anular(Venta venta, String motivo);

  /// Las de un periodo, con sus totales.
  Future<({List<Venta> ventas, ResumenVentas resumen})> listar(
    DateTime desde,
    DateTime hasta, {
    int pagina = 1,
  });

  /// Lo que compró un cliente en un día, con su total.
  Future<({List<Venta> ventas, ResumenVentas resumen})> deCliente(
    int clienteId,
    DateTime dia,
  );

  /// Cómo quedaría una venta corregida, sin guardar nada.
  Future<Cotizacion> cotizarCambio(int ventaId, List<LineaVenta> lineas);

  /// Corrige una nota de venta. Repetir la misma [referencia] no la cambia dos
  /// veces.
  Future<Venta> editar(
    Venta venta,
    List<LineaVenta> lineas,
    Pago pago, {
    required String referencia,
  });
}
