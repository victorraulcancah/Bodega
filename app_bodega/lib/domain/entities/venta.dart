import 'facturacion.dart';
import 'gestion.dart';
import 'producto.dart';

/// Cómo se comporta un medio de pago. Los nombres coinciden con los de la API.
enum TipoPago {
  efectivo('Efectivo', 'Entra a la caja y da vuelto'),
  digital('Digital', 'Yape, Plin, tarjeta o transferencia'),
  credito('Fiado', 'Se anota quién debe');

  const TipoPago(this.nombre, this.explicacion);

  final String nombre;
  final String explicacion;
}

/// Una forma de pago que la bodega acepta ("Yape", "Tarjeta").
class MedioPago {
  final int id;
  final String nombre;
  final TipoPago tipo;

  /// Lo que el cliente necesita saber: número de Yape, cuenta…
  final String? detalle;
  final bool activo;

  const MedioPago({
    required this.id,
    required this.nombre,
    required this.tipo,
    this.detalle,
    this.activo = true,
  });
}

class Pago {
  final MedioPago medio;

  /// En efectivo: con cuánto paga el cliente.
  final double? recibido;

  /// En el fiado: quién se lo lleva.
  final String? cliente;

  /// Un cliente ya registrado.
  final int? clienteId;

  /// null: queda como nota de venta.
  final DatosComprobante? comprobante;

  const Pago(
    this.medio, {
    this.recibido,
    this.cliente,
    this.clienteId,
    this.comprobante,
  });
}

/// Una venta ya cobrada, tal como la guardó el servidor.
class Venta {
  final int id;

  /// Número de la nota de venta; no es un comprobante de SUNAT.
  final String numero;

  /// Su boleta o factura; null si quedó solo como nota de venta.
  final ComprobanteVenta? comprobante;
  final DateTime fecha;
  final List<Movimiento> lineas;

  /// El nombre del medio de pago con el que se cobró.
  final String medio;
  final TipoPago tipo;
  final double? recibido;
  final double vuelto;
  final String? cliente;
  final double total;

  /// null: sin permiso de ver ganancias.
  final double? ganancia;

  /// Lo ya cobrado de lo fiado.
  final double pagado;

  /// null: sigue vigente.
  final Anulacion? anulada;

  const Venta({
    required this.id,
    required this.numero,
    required this.fecha,
    required this.lineas,
    required this.medio,
    required this.tipo,
    required this.total,
    this.ganancia,
    this.recibido,
    this.vuelto = 0,
    this.cliente,
    this.comprobante,
    this.pagado = 0,
    this.anulada,
  });

  Venta conComprobante(ComprobanteVenta nuevo) => Venta(
    id: id,
    numero: numero,
    fecha: fecha,
    lineas: lineas,
    medio: medio,
    tipo: tipo,
    total: total,
    ganancia: ganancia,
    recibido: recibido,
    vuelto: vuelto,
    cliente: cliente,
    comprobante: nuevo,
    pagado: pagado,
    anulada: anulada,
  );
}

/// Totales de un grupo de ventas.
class ResumenVentas {
  final int cantidad;
  final double total;
  final double? ganancia;

  const ResumenVentas({this.cantidad = 0, this.total = 0, this.ganancia});
}
