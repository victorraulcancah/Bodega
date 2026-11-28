import '../entities/producto.dart';
import 'reglas_inventario.dart';

/// Un renglón de la mercadería que está llegando: "3 cajas a S/ 27".
class LineaCompra {
  final int productoId;
  final Presentacion presentacion;

  /// Cuántas presentaciones llegaron.
  final double cantidad;

  /// Lo que cuesta cada una.
  final double costoUnitario;

  const LineaCompra({
    required this.productoId,
    required this.presentacion,
    required this.cantidad,
    required this.costoUnitario,
  });

  double get total =>
      double.parse((cantidad * costoUnitario).toStringAsFixed(2));

  bool es(int producto, Presentacion otra) =>
      productoId == producto && presentacion.id == otra.id;

  LineaCompra copyWith({double? cantidad, double? costoUnitario}) =>
      LineaCompra(
        productoId: productoId,
        presentacion: presentacion,
        cantidad: cantidad ?? this.cantidad,
        costoUnitario: costoUnitario ?? this.costoUnitario,
      );
}

/// Leer otra vez lo mismo sube la cantidad en uno. Una línea nueva propone el
/// costo que ya se conoce de esa presentación.
List<LineaCompra> agregarLectura(List<LineaCompra> lineas, Hallazgo leido) {
  final (:producto, :presentacion) = leido;

  if (lineas.any((l) => l.es(producto.id, presentacion))) {
    return [
      for (final l in lineas)
        l.es(producto.id, presentacion)
            ? l.copyWith(cantidad: l.cantidad + 1)
            : l,
    ];
  }

  return [
    ...lineas,
    LineaCompra(
      productoId: producto.id,
      presentacion: presentacion,
      cantidad: 1,
      costoUnitario: double.parse(
        costoDe(producto, presentacion).toStringAsFixed(2),
      ),
    ),
  ];
}

/// Lo que pasaría al recibir todo. Es todo o nada: si una línea está mal,
/// lanza el error y no se guarda ninguna.
List<Resultado> calcularRecepcion(
  List<LineaCompra> lineas,
  Producto Function(int id) buscar,
) {
  if (lineas.isEmpty) {
    throw const ErrorInventario('Agrega al menos un producto.');
  }

  // Un producto puede venir en varias líneas (cajas y unidades sueltas): cada
  // una parte de cómo lo dejó la anterior.
  final actualizados = <int, Producto>{};

  return [
    for (final linea in lineas)
      _recibirLinea(
        linea,
        actualizados[linea.productoId] ?? buscar(linea.productoId),
        actualizados,
      ),
  ];
}

Resultado _recibirLinea(
  LineaCompra linea,
  Producto producto,
  Map<int, Producto> actualizados,
) {
  try {
    final resultado = registrarCompra(
      producto,
      // Si llegó así, así se compra.
      linea.presentacion.copyWith(seCompra: true),
      linea.cantidad,
      linea.total,
    );
    actualizados[producto.id] = resultado.producto;
    return resultado;
  } on ErrorInventario catch (e) {
    throw ErrorInventario('${producto.nombre}: ${e.mensaje}');
  }
}
