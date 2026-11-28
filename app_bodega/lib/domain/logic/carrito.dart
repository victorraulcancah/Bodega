import '../entities/lineas.dart';
import '../entities/producto.dart';
import 'medidas.dart';

/// Si al elegirlo hay que preguntar cuánto: lo que se pesa o mide suelto.
bool pidePeso(Hallazgo elegido) =>
    presentacionSuelta(elegido.producto)?.id == elegido.presentacion.id;

/// "2 × Fardo x 10" o "250 g". De lo suelto que aún no se pesó dice lo pedido.
String describirLinea(LineaVenta linea) {
  final pedido = linea.suelto;
  if (pedido == null) {
    return '${textoCantidad(linea.cantidad)} × ${linea.presentacion.nombre}';
  }

  final unidad = linea.producto.unidadBase;
  if (linea.cantidad > 0) return describirMedida(unidad, linea.cantidad);

  return switch (pedido.modo) {
    ModoSuelto.medida => describirMedida(unidad, pedido.valor),
    ModoSuelto.chica =>
      '${textoCantidad(pedido.valor)} ${medidaChica(unidad).simbolo}',
    ModoSuelto.monto => 'por S/ ${pedido.valor.toStringAsFixed(2)}',
  };
}

/// Suma una línea. Los empaques iguales al mismo precio se juntan; cada pesada
/// suelta va aparte.
List<LineaVenta> agregarAlCarrito(List<LineaVenta> carrito, LineaVenta nueva) {
  final igual = carrito.indexWhere(
    (l) =>
        l.suelto == null &&
        nueva.suelto == null &&
        l.producto.id == nueva.producto.id &&
        l.presentacion.id == nueva.presentacion.id &&
        l.precio == nueva.precio,
  );
  if (igual < 0) return [...carrito, nueva];

  return [
    for (final (i, linea) in carrito.indexed)
      i == igual ? linea.conCantidad(linea.cantidad + nueva.cantidad) : linea,
  ];
}

/// Leer otra vez lo mismo que llega sube la cantidad. Una línea nueva propone el
/// costo que ya se conoce de esa presentación.
List<LineaCompra> agregarLectura(
  List<LineaCompra> lineas,
  Hallazgo leido, {
  double cantidad = 1,
}) {
  final (:producto, :presentacion) = leido;
  if (lineas.any((l) => l.es(producto, presentacion))) {
    return [
      for (final l in lineas)
        l.es(producto, presentacion)
            ? l.copyWith(cantidad: l.cantidad + cantidad)
            : l,
    ];
  }

  return [
    ...lineas,
    LineaCompra(
      producto: producto,
      presentacion: presentacion,
      cantidad: cantidad,
      costoUnitario: costoDe(producto, presentacion) ?? 0,
    ),
  ];
}
