import '../entities/producto.dart';

/// Una compra o venta que no se puede hacer, con el motivo para mostrar.
class ErrorInventario implements Exception {
  final String mensaje;

  const ErrorInventario(this.mensaje);

  @override
  String toString() => mensaje;
}

typedef Resultado = ({Producto producto, Movimiento movimiento});

/// Margen para comparar cantidades con decimales.
const _tolerancia = 0.0005;

double _redondear(double valor, int decimales) =>
    double.parse(valor.toStringAsFixed(decimales));

/// "12", "12.5", "0.125": hasta tres decimales, sin ceros de más.
String textoCantidad(double valor) {
  final texto = valor.toStringAsFixed(3);
  return texto.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// Lo suelto de un producto a granel admite decimales (1.250 kg); los empaques
/// y las unidades se cuentan enteros.
bool admiteDecimales(Producto producto, Presentacion presentacion) =>
    producto.unidadBase.fraccionable && presentacion.esBase;

void _validarCantidad(Producto p, Presentacion pr, double cantidad) {
  if (cantidad <= 0) {
    throw const ErrorInventario('Escribe una cantidad mayor que cero.');
  }
  if (!admiteDecimales(p, pr) && cantidad != cantidad.roundToDouble()) {
    throw ErrorInventario('"${pr.nombre}" se cuenta en números enteros.');
  }
}

/// Entra mercadería. El stock sube en unidades base y el costo pasa a ser el
/// promedio ponderado entre lo que había y lo que llega.
Resultado registrarCompra(
  Producto producto,
  Presentacion presentacion,
  double cantidad,
  double costoTotal, {
  DateTime? fecha,
}) {
  if (!presentacion.seCompra) {
    throw ErrorInventario('"${presentacion.nombre}" no se usa para comprar.');
  }
  _validarCantidad(producto, presentacion, cantidad);
  if (costoTotal <= 0) {
    throw const ErrorInventario('Escribe cuánto pagaste.');
  }

  final entran = _redondear(cantidad * presentacion.factor, 3);
  final stock = _redondear(producto.stock + entran, 3);
  final valorAnterior = producto.stock * producto.costoPromedio;

  return (
    producto: producto.copyWith(
      stock: stock,
      costoPromedio: _redondear((valorAnterior + costoTotal) / stock, 6),
    ),
    movimiento: Movimiento(
      tipo: TipoMovimiento.compra,
      fecha: fecha ?? DateTime.now(),
      presentacion: presentacion.nombre,
      cantidad: cantidad,
      unidadesBase: entran,
      importe: _redondear(costoTotal, 2),
      stockResultante: stock,
    ),
  );
}

/// Sale mercadería. Descuenta unidades base y calcula la ganancia contra el
/// costo promedio. Por defecto cobra el precio de la presentación.
Resultado registrarVenta(
  Producto producto,
  Presentacion presentacion,
  double cantidad, {
  double? precio,
  DateTime? fecha,
}) {
  if (!presentacion.seVende) {
    throw ErrorInventario('"${presentacion.nombre}" no se vende.');
  }
  _validarCantidad(producto, presentacion, cantidad);

  final precioUnitario = precio ?? presentacion.precioVenta;
  if (precioUnitario <= 0) {
    throw const ErrorInventario('Falta el precio de venta.');
  }

  final salen = _redondear(cantidad * presentacion.factor, 3);
  if (salen > producto.stock + _tolerancia) {
    throw ErrorInventario(
      'No alcanza el stock: hay ${textoCantidad(producto.stock)} '
      '${producto.unidadBase.simbolo} y se necesitan ${textoCantidad(salen)}.',
    );
  }

  final stock = _redondear(producto.stock - salen, 3);
  final importe = _redondear(cantidad * precioUnitario, 2);

  return (
    producto: producto.copyWith(stock: stock < _tolerancia ? 0 : stock),
    movimiento: Movimiento(
      tipo: TipoMovimiento.venta,
      fecha: fecha ?? DateTime.now(),
      presentacion: presentacion.nombre,
      cantidad: cantidad,
      unidadesBase: salen,
      importe: importe,
      ganancia: _redondear(importe - salen * producto.costoPromedio, 2),
      stockResultante: stock < _tolerancia ? 0 : stock,
    ),
  );
}

/// Lo que cuesta una presentación según el costo promedio actual.
double costoDe(Producto producto, Presentacion presentacion) =>
    _redondear(producto.costoPromedio * presentacion.factor, 2);

/// Ganancia sobre el costo (0.25 = 25 %). `null` si falta precio o costo.
double? margenDe(Producto producto, Presentacion presentacion) {
  final costo = producto.costoPromedio * presentacion.factor;
  if (costo <= 0 || presentacion.precioVenta <= 0) return null;
  return (presentacion.precioVenta - costo) / costo;
}

/// El stock como se lo mira en el almacén: "2 × Saco 50 kg + 12.5 kg".
String describirStock(Producto producto) {
  final simbolo = producto.unidadBase.simbolo;
  final empaques = producto.presentaciones.where((p) => p.factor > 1).toList()
    // Primero el empaque más grande de los que se compran.
    ..sort((a, b) {
      if (a.seCompra != b.seCompra) return a.seCompra ? -1 : 1;
      return b.factor.compareTo(a.factor);
    });

  if (empaques.isEmpty || producto.stock < empaques.first.factor) {
    return '${textoCantidad(producto.stock)} $simbolo';
  }

  final mayor = empaques.first;
  final completos = ((producto.stock + _tolerancia) / mayor.factor).floor();
  final resto = _redondear(producto.stock - completos * mayor.factor, 3);

  return [
    '$completos × ${mayor.nombre}',
    if (resto > _tolerancia) '${textoCantidad(resto)} $simbolo',
  ].join(' + ');
}
