import 'package:flutter/foundation.dart';

import '../domain/entities/venta.dart';
import '../domain/logic/venta.dart';
import '../domain/repositories/catalogo_repository.dart';
import '../domain/repositories/ventas_repository.dart';

/// Ventas de demostración: viven en memoria y se reinician al cerrar la app.
class VentasDemo extends ChangeNotifier implements VentasRepository {
  VentasDemo(this._catalogo);

  /// De aquí sale la mercadería.
  final CatalogoRepository _catalogo;

  final List<Venta> _ventas = [];

  @override
  List<Venta> get ventas => List.unmodifiable(_ventas.reversed);

  @override
  Venta cobrar(List<LineaVenta> lineas, Pago pago) {
    final total = totalDe(lineas);
    // El pago se revisa antes de tocar el stock.
    validarPago(total, pago);
    final resultados = _catalogo.despachar(lineas);

    final venta = Venta(
      id: _ventas.length + 1,
      fecha: DateTime.now(),
      detalle: [
        for (final (i, linea) in lineas.indexed)
          DetalleVenta(
            producto: resultados[i].producto.nombre,
            cantidad: describirLinea(linea, resultados[i].producto.unidadBase),
            importe: linea.importe,
          ),
      ],
      pago: pago,
      total: total,
      ganancia: double.parse(
        resultados
            .fold<double>(0, (suma, r) => suma + r.movimiento.ganancia!)
            .toStringAsFixed(2),
      ),
    );

    _ventas.add(venta);
    notifyListeners();
    return venta;
  }
}
