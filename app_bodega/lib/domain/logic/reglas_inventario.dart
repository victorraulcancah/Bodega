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

/// La medida chica de cada unidad: gramos, mililitros o centímetros.
({String nombre, String simbolo, int porUnidad}) medidaChica(
  UnidadBase unidad,
) => switch (unidad) {
  UnidadBase.kilogramo => (nombre: 'Gramos', simbolo: 'g', porUnidad: 1000),
  UnidadBase.litro => (nombre: 'Mililitros', simbolo: 'ml', porUnidad: 1000),
  UnidadBase.metro => (nombre: 'Centímetros', simbolo: 'cm', porUnidad: 100),
  UnidadBase.unidad => (nombre: 'Unidades', simbolo: 'und', porUnidad: 1),
};

/// "250 g", "1 kg 250 g", "2 kg".
String describirMedida(UnidadBase unidad, double valor) {
  if (!unidad.fraccionable) return '${textoCantidad(valor)} ${unidad.simbolo}';

  final chica = medidaChica(unidad);
  final total = (valor * chica.porUnidad).round();
  final enteras = total ~/ chica.porUnidad;
  final resto = total % chica.porUnidad;

  return [
    if (enteras > 0 || resto == 0) '$enteras ${unidad.simbolo}',
    if (resto > 0) '$resto ${chica.simbolo}',
  ].join(' ');
}

/// La presentación con la que se vende suelto (el precio por kilo), si la hay.
Presentacion? presentacionSuelta(Producto producto) {
  if (!producto.unidadBase.fraccionable) return null;
  for (final p in producto.presentaciones) {
    if (p.esBase && p.seVende && p.precioVenta > 0) return p;
  }
  return null;
}

/// El precio propio de una fracción (¼ kg, ½ kg), si se definió para ese peso.
Presentacion? precioDeFraccion(Producto producto, double unidades) {
  for (final p in producto.presentaciones) {
    if (p.seVende &&
        p.factor < 1 &&
        p.precioVenta > 0 &&
        (p.factor - unidades).abs() < _tolerancia) {
      return p;
    }
  }
  return null;
}

typedef Cobro = ({double importe, String regla});

/// Cuánto cobrar por un peso suelto: el precio propio de la fracción o, si no
/// lo tiene, proporcional al kilo. [redondear] baja a los diez céntimos, a
/// favor del cliente.
Cobro cobrarSuelto(
  Producto producto,
  double unidades, {
  bool redondear = true,
}) {
  final fraccion = precioDeFraccion(producto, unidades);
  if (fraccion != null) {
    return (
      importe: fraccion.precioVenta,
      regla: 'precio de ${fraccion.nombre}',
    );
  }

  final suelta = presentacionSuelta(producto);
  if (suelta == null) {
    throw const ErrorInventario('Este producto no se vende suelto.');
  }

  final exacto = _redondear(unidades * suelta.precioVenta, 2);
  if (!redondear) return (importe: exacto, regla: 'proporcional');

  final abajo = (exacto * 10 + 0.000001).floorToDouble() / 10;
  return (
    importe: abajo,
    regla: abajo == exacto ? 'proporcional' : 'redondeado a favor del cliente',
  );
}

/// Cuánto despachar cuando el cliente pide "S/ 2 de arroz". Se redondea hacia
/// abajo a la medida chica (gramo, mililitro).
double medidaPorMonto(Producto producto, double monto) {
  final suelta = presentacionSuelta(producto);
  if (suelta == null) {
    throw const ErrorInventario('Este producto no se vende suelto.');
  }

  final porUnidad = medidaChica(producto.unidadBase).porUnidad;
  return (monto / suelta.precioVenta * porUnidad + 0.000001).floorToDouble() /
      porUnidad;
}

/// Cómo se indica cuánto se vende suelto: en kilos o litros, en la medida
/// chica (gramos) o por un monto en soles.
enum ModoSuelto { medida, chica, monto }

/// Convierte lo que pide el cliente en cuánto despachar y cuánto cobrar.
({double unidades, Cobro cobro}) pesarSuelto(
  Producto producto,
  ModoSuelto modo,
  double valor, {
  bool redondear = true,
}) {
  switch (modo) {
    case ModoSuelto.medida:
      return (
        unidades: valor,
        cobro: cobrarSuelto(producto, valor, redondear: redondear),
      );
    case ModoSuelto.chica:
      final chica = medidaChica(producto.unidadBase);
      if (valor != valor.roundToDouble()) {
        throw ErrorInventario('Escribe ${chica.nombre.toLowerCase()} enteros.');
      }
      final unidades = valor / chica.porUnidad;
      return (
        unidades: unidades,
        cobro: cobrarSuelto(producto, unidades, redondear: redondear),
      );
    case ModoSuelto.monto:
      if (valor <= 0) {
        throw const ErrorInventario('Escribe cuánto pide el cliente.');
      }
      return (
        unidades: medidaPorMonto(producto, valor),
        cobro: (importe: valor, regla: 'lo que alcanza con ese monto'),
      );
  }
}

/// Venta pesada al momento: sale [unidades] (en la unidad base) y se cobra
/// [importe], que ya viene calculado.
Resultado registrarVentaSuelta(
  Producto producto,
  double unidades,
  double importe, {
  DateTime? fecha,
}) {
  final suelta = presentacionSuelta(producto);
  if (suelta == null) {
    throw const ErrorInventario('Este producto no se vende suelto.');
  }

  final salen = _redondear(unidades, 3);
  if (salen <= 0) {
    throw const ErrorInventario('Escribe una cantidad mayor que cero.');
  }
  if (importe <= 0) {
    throw const ErrorInventario('Sale en S/ 0.00: vende un poco más.');
  }
  if (salen > producto.stock + _tolerancia) {
    throw ErrorInventario(
      'No alcanza el stock: hay '
      '${describirMedida(producto.unidadBase, producto.stock)}.',
    );
  }

  final resto = _redondear(producto.stock - salen, 3);
  final stock = resto < _tolerancia ? 0.0 : resto;

  return (
    producto: producto.copyWith(stock: stock),
    movimiento: Movimiento(
      tipo: TipoMovimiento.venta,
      fecha: fecha ?? DateTime.now(),
      presentacion: suelta.nombre,
      cantidad: salen,
      unidadesBase: salen,
      importe: _redondear(importe, 2),
      ganancia: _redondear(importe - salen * producto.costoPromedio, 2),
      stockResultante: stock,
      suelto: true,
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
