import '../../core/utils/format.dart';
import '../entities/producto.dart';
import '../entities/venta.dart';
import 'reglas_inventario.dart';

double _soles(double valor) => double.parse(valor.toStringAsFixed(2));

/// Un renglón del carrito: "2 fardos a S/ 235" o "250 g por S/ 1.20".
class LineaVenta {
  final int productoId;
  final Presentacion presentacion;

  /// Cuántas presentaciones; en lo suelto, cuánto se pesó en la unidad base.
  final double cantidad;

  /// Lo que se cobra por cada presentación. En lo suelto no se usa.
  final double precio;

  /// Solo en lo suelto: lo que se cobra por lo pesado.
  final double? importeSuelto;

  const LineaVenta({
    required this.productoId,
    required this.presentacion,
    required this.cantidad,
    required this.precio,
  }) : importeSuelto = null;

  const LineaVenta.suelta({
    required this.productoId,
    required this.presentacion,
    required this.cantidad,
    required double importe,
  }) : precio = 0,
       importeSuelto = importe;

  bool get suelta => importeSuelto != null;

  double get importe => importeSuelto ?? _soles(cantidad * precio);

  /// Cambia cuántos empaques son. Lo suelto se vuelve a pesar, no se cuenta.
  LineaVenta conCantidad(double nueva) => LineaVenta(
    productoId: productoId,
    presentacion: presentacion,
    cantidad: nueva,
    precio: precio,
  );
}

/// "2 × Fardo x 10" o "250 g".
String describirLinea(LineaVenta linea, UnidadBase unidad) => linea.suelta
    ? describirMedida(unidad, linea.cantidad)
    : '${textoCantidad(linea.cantidad)} × ${linea.presentacion.nombre}';

/// Si al elegirlo hay que preguntar cuánto: lo que se pesa o mide suelto.
bool pidePeso(Hallazgo elegido) =>
    presentacionSuelta(elegido.producto)?.id == elegido.presentacion.id;

/// Suma una línea. Los empaques iguales al mismo precio se juntan; cada pesada
/// suelta va aparte.
List<LineaVenta> agregarAlCarrito(List<LineaVenta> carrito, LineaVenta nueva) {
  final igual = carrito.indexWhere(
    (l) =>
        !l.suelta &&
        !nueva.suelta &&
        l.productoId == nueva.productoId &&
        l.presentacion.id == nueva.presentacion.id &&
        l.precio == nueva.precio,
  );
  if (igual < 0) return [...carrito, nueva];

  return [
    for (final (i, linea) in carrito.indexed)
      i == igual ? linea.conCantidad(linea.cantidad + nueva.cantidad) : linea,
  ];
}

double totalDe(List<LineaVenta> lineas) =>
    _soles(lineas.fold(0, (suma, l) => suma + l.importe));

/// Lo que pasaría al vender todo el carrito. Es todo o nada: si una línea no se
/// puede, lanza el error y no se vende ninguna.
List<Resultado> calcularVenta(
  List<LineaVenta> lineas,
  Producto Function(int id) buscar,
) {
  if (lineas.isEmpty) {
    throw const ErrorInventario('Agrega al menos un producto.');
  }

  // Un producto puede ir en varias líneas (un saco y 250 g): cada una parte
  // del stock que dejó la anterior.
  final actualizados = <int, Producto>{};

  return [
    for (final linea in lineas)
      _venderLinea(
        linea,
        actualizados[linea.productoId] ?? buscar(linea.productoId),
        actualizados,
      ),
  ];
}

Resultado _venderLinea(
  LineaVenta linea,
  Producto producto,
  Map<int, Producto> actualizados,
) {
  try {
    final resultado = linea.suelta
        ? registrarVentaSuelta(producto, linea.cantidad, linea.importe)
        : registrarVenta(
            producto,
            linea.presentacion,
            linea.cantidad,
            precio: linea.precio,
          );
    actualizados[producto.id] = resultado.producto;
    return resultado;
  } on ErrorInventario catch (e) {
    throw ErrorInventario('${producto.nombre}: ${e.mensaje}');
  }
}

/// Revisa que el pago cubra el total; si no, explica qué falta.
void validarPago(double total, Pago pago) {
  switch (pago.medio) {
    case MedioPago.efectivo:
      final recibido = pago.recibido ?? 0;
      if (recibido < total - 0.001) {
        throw ErrorInventario('Faltan ${formatMoney(total - recibido)}.');
      }
    case MedioPago.fiado:
      if ((pago.cliente?.trim() ?? '').isEmpty) {
        throw const ErrorInventario('Escribe quién se lleva fiado.');
      }
    case MedioPago.yape || MedioPago.plin:
      break;
  }
}

/// Las ventas de un día.
List<Venta> ventasDelDia(List<Venta> ventas, DateTime dia) => [
  for (final v in ventas)
    if (v.fecha.year == dia.year &&
        v.fecha.month == dia.month &&
        v.fecha.day == dia.day)
      v,
];
