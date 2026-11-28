/// Lo que el servidor calcula que pasaría con una venta o una compra, antes de
/// confirmarla.
class Cotizacion {
  final double total;

  /// Solo en las ventas.
  final double? ganancia;

  final List<LineaCotizada> lineas;

  const Cotizacion({required this.total, required this.lineas, this.ganancia});
}

class LineaCotizada {
  final double cantidad;
  final double unidadesBase;
  final double importe;
  final double? ganancia;
  final double stockResultante;
  final double? costoPromedio;

  /// Cómo se calculó el precio de lo suelto ("precio de ¼ kg").
  final String? regla;

  const LineaCotizada({
    required this.cantidad,
    required this.unidadesBase,
    required this.importe,
    required this.stockResultante,
    this.costoPromedio,
    this.ganancia,
    this.regla,
  });
}
