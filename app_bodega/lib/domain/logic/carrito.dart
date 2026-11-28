import '../entities/lineas.dart';
import '../entities/producto.dart';
import 'medidas.dart';

/// Si al elegirlo hay que preguntar cuánto: lo que se pesa o mide suelto.
bool pidePeso(Hallazgo elegido) =>
    presentacionSuelta(elegido.producto)?.id == elegido.presentacion.id;

/// "2 × Fardo x 10" o "250 g".
String describirLinea(LineaVenta linea) => linea.suelto != null
    ? describirMedida(linea.producto.unidadBase, linea.cantidad)
    : '${textoCantidad(linea.cantidad)} × ${linea.presentacion.nombre}';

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

/// Leer otra vez lo mismo que llega sube la cantidad en uno. Una línea nueva
/// propone el costo que ya se conoce de esa presentación.
List<LineaCompra> agregarLectura(List<LineaCompra> lineas, Hallazgo leido) {
  final (:producto, :presentacion) = leido;

  if (lineas.any((l) => l.es(producto, presentacion))) {
    return [
      for (final l in lineas)
        l.es(producto, presentacion) ? l.copyWith(cantidad: l.cantidad + 1) : l,
    ];
  }

  return [
    ...lineas,
    LineaCompra(
      producto: producto,
      presentacion: presentacion,
      cantidad: 1,
      costoUnitario: costoDe(producto, presentacion) ?? 0,
    ),
  ];
}
