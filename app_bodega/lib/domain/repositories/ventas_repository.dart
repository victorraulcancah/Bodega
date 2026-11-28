import 'package:flutter/foundation.dart';

import '../entities/cotizacion.dart';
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

  /// Cuánto se cobraría y qué saldría del stock, sin guardar nada.
  Future<Cotizacion> cotizar(List<LineaVenta> lineas);

  /// Cobra: todo o nada. Repetir la misma [referencia] no cobra dos veces.
  Future<Venta> cobrar(
    List<LineaVenta> lineas,
    Pago pago, {
    required String referencia,
  });
}
