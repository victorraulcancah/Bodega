import 'producto.dart';

/// Cómo paga el cliente. Los nombres coinciden con los de la API.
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

/// Una venta ya cobrada, tal como la guardó el servidor.
class Venta {
  final int id;

  /// Número de la nota de venta; no es un comprobante de SUNAT.
  final String numero;
  final DateTime fecha;
  final List<Movimiento> lineas;
  final MedioPago medio;
  final double? recibido;
  final double vuelto;
  final String? cliente;
  final double total;

  /// null: sin permiso de ver ganancias.
  final double? ganancia;

  const Venta({
    required this.id,
    required this.numero,
    required this.fecha,
    required this.lineas,
    required this.medio,
    required this.total,
    this.ganancia,
    this.recibido,
    this.vuelto = 0,
    this.cliente,
  });
}

/// Totales de un grupo de ventas.
class ResumenVentas {
  final int cantidad;
  final double total;
  final double? ganancia;

  const ResumenVentas({this.cantidad = 0, this.total = 0, this.ganancia});
}
