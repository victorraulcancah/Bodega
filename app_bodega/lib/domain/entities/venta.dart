/// Cómo paga el cliente.
enum MedioPago {
  efectivo('Efectivo'),
  yape('Yape'),
  plin('Plin'),
  fiado('Fiado');

  const MedioPago(this.nombre);

  final String nombre;
}

class Pago {
  final MedioPago medio;

  /// En efectivo: con cuánto paga el cliente.
  final double? recibido;

  /// En el fiado: quién se lo lleva.
  final String? cliente;

  const Pago(this.medio, {this.recibido, this.cliente});
}

/// Un renglón de la nota de venta, tal como se cobró.
class DetalleVenta {
  final String producto;

  /// "2 × Fardo x 10" o "250 g".
  final String cantidad;
  final double importe;

  const DetalleVenta({
    required this.producto,
    required this.cantidad,
    required this.importe,
  });
}

/// Una venta ya cobrada.
class Venta {
  final int id;
  final DateTime fecha;
  final List<DetalleVenta> detalle;
  final Pago pago;
  final double total;

  /// Lo cobrado menos lo que costó la mercadería.
  final double ganancia;

  const Venta({
    required this.id,
    required this.fecha,
    required this.detalle,
    required this.pago,
    required this.total,
    required this.ganancia,
  });

  /// Número interno de la nota de venta; no es un comprobante de SUNAT.
  String get numero => 'NV-${id.toString().padLeft(6, '0')}';

  /// Lo que se devuelve cuando paga en efectivo.
  double get vuelto {
    final recibido = pago.recibido;
    return recibido == null
        ? 0
        : double.parse((recibido - total).toStringAsFixed(2));
  }
}
