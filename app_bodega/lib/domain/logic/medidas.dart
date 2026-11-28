/// Cómo se escriben y se muestran cantidades, stock y márgenes. Las reglas que
/// cambian datos viven en el servidor.
library;

import '../entities/producto.dart';

/// "12", "12.5", "0.125": hasta tres decimales, sin ceros de más.
String textoCantidad(double valor) {
  final texto = valor.toStringAsFixed(3);
  return texto.replaceFirst(RegExp(r'\.?0+$'), '');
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

/// Lo que cuesta una presentación según el costo promedio actual. null si no se
/// pueden ver los costos.
double? costoDe(Producto producto, Presentacion presentacion) {
  final costo = producto.costoPromedio;
  return costo == null
      ? null
      : double.parse((costo * presentacion.factor).toStringAsFixed(2));
}

/// Ganancia sobre el costo (0.25 = 25 %). `null` si falta precio o costo.
double? margenDe(Producto producto, Presentacion presentacion) {
  final costo = (producto.costoPromedio ?? 0) * presentacion.factor;
  if (costo <= 0 || presentacion.precioVenta <= 0) return null;
  return (presentacion.precioVenta - costo) / costo;
}

/// El stock como se lo mira en el almacén: "2 × Saco 50 kg + 12.5 kg".
String describirStock(Producto producto) {
  const tolerancia = 0.0005;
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
  final completos = ((producto.stock + tolerancia) / mayor.factor).floor();
  final resto = double.parse(
    (producto.stock - completos * mayor.factor).toStringAsFixed(3),
  );

  return [
    '$completos × ${mayor.nombre}',
    if (resto > tolerancia) '${textoCantidad(resto)} $simbolo',
  ].join(' + ');
}
