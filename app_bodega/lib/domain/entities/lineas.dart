import 'producto.dart';

/// Cómo se pide lo suelto: en kilos o litros, en gramos, o por un monto en
/// soles. Los nombres coinciden con los de la API.
enum ModoSuelto { medida, chica, monto }

/// "300 gramos" o "S/ 2 de arroz": el servidor calcula cuánto sale y cuánto es.
class PedidoSuelto {
  final ModoSuelto modo;
  final double valor;
  final bool redondear;

  const PedidoSuelto(this.modo, this.valor, {this.redondear = true});
}

/// Un renglón del carrito.
class LineaVenta {
  final Producto producto;
  final Presentacion presentacion;

  /// Cuántas presentaciones; en lo suelto, cuánto se pesó en la unidad base.
  final double cantidad;

  /// Precio distinto al de la presentación (rebaja). null: el del servidor.
  final double? precio;

  /// Solo en lo suelto.
  final PedidoSuelto? suelto;

  /// Lo que el servidor calculó al pesarlo.
  final double? importeSuelto;

  /// Al corregir una venta: la línea que ya tenía, que mantiene su precio.
  final int? lineaId;

  const LineaVenta({
    required this.producto,
    required this.presentacion,
    required this.cantidad,
    this.precio,
    this.lineaId,
  }) : suelto = null,
       importeSuelto = null;

  const LineaVenta.suelta({
    required this.producto,
    required this.presentacion,
    required this.cantidad,
    required PedidoSuelto this.suelto,
    required double importe,
    this.lineaId,
  }) : precio = null,
       importeSuelto = importe;

  double get precioUnitario => precio ?? presentacion.precioVenta;

  /// Para mostrar mientras el servidor confirma el total.
  double get importe =>
      importeSuelto ??
      double.parse((cantidad * precioUnitario).toStringAsFixed(2));

  /// Cambia cuántos empaques son. Lo suelto se vuelve a pesar, no se cuenta.
  LineaVenta conCantidad(double nueva) => LineaVenta(
    producto: producto,
    presentacion: presentacion,
    cantidad: nueva,
    precio: precio,
    lineaId: lineaId,
  );
}

/// Un renglón de la mercadería que llega: "3 cajas a S/ 27".
class LineaCompra {
  final Producto producto;
  final Presentacion presentacion;
  final double cantidad;

  /// Lo que cuesta cada una.
  final double costoUnitario;

  /// Lo pagado por toda la línea, cuando se anota así.
  final double? costoTotal;

  const LineaCompra({
    required this.producto,
    required this.presentacion,
    required this.cantidad,
    this.costoUnitario = 0,
    this.costoTotal,
  });

  double get total =>
      costoTotal ?? double.parse((cantidad * costoUnitario).toStringAsFixed(2));

  bool es(Producto otro, Presentacion de) =>
      producto.id == otro.id && presentacion.id == de.id;

  LineaCompra copyWith({double? cantidad, double? costoUnitario}) =>
      LineaCompra(
        producto: producto,
        presentacion: presentacion,
        cantidad: cantidad ?? this.cantidad,
        costoUnitario: costoUnitario ?? this.costoUnitario,
      );
}
