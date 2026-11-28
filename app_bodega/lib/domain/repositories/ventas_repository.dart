import 'package:flutter/foundation.dart';

import '../entities/venta.dart';
import '../logic/venta.dart';

/// Las ventas del negocio. Hoy lo cumple la demo en memoria; después, una
/// implementación contra la API.
abstract class VentasRepository implements Listenable {
  /// De la más reciente a la más antigua.
  List<Venta> get ventas;

  /// Cobra el carrito: descuenta el stock y guarda la venta. Todo o nada.
  Venta cobrar(List<LineaVenta> lineas, Pago pago);
}
