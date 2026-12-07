import '../entities/lineas.dart';
import '../entities/producto.dart';
import '../entities/venta.dart';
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
        // Lo que ya tenía una venta no se junta con lo nuevo: cambia el precio.
        l.lineaId == null &&
        nueva.lineaId == null &&
        l.descuento == null &&
        nueva.descuento == null &&
        !l.regalo &&
        !nueva.regalo &&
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

/// Lo que se llevó en una venta, vuelto a armar como carrito. Con [conservar]
/// son las mismas líneas (mantienen su precio); si no, son líneas nuevas para
/// cobrar otra vez, y en `faltan` queda lo que ya no está en el catálogo.
({List<LineaVenta> lineas, List<String> faltan}) carritoDeVenta(
  Venta venta,
  Producto? Function(int id) buscar, {
  required bool conservar,
  bool puedeRebajar = false,
  bool puedeDescontar = false,
}) {
  final lineas = <LineaVenta>[];
  final faltan = <String>[];

  for (final vendida in venta.lineas) {
    final id = vendida.productoId;
    final conocido = id == null ? null : buscar(id);
    final presentaciones = conocido?.presentaciones ?? const <Presentacion>[];
    final encontrada =
        presentaciones
            .where((p) => p.id == vendida.presentacionId)
            .firstOrNull ??
        presentaciones
            .where((p) => p.nombre == vendida.presentacion)
            .firstOrNull;

    if (!conservar && (conocido == null || encontrada == null)) {
      faltan.add(vendida.producto);
      continue;
    }

    // Lo que ya se vendió se muestra aunque el producto se haya borrado.
    final producto =
        conocido ??
        Producto(
          id: id ?? 0,
          nombre: vendida.producto,
          categoria: '',
          unidadBase: vendida.unidad ?? UnidadBase.unidad,
          presentaciones: const [],
        );
    final presentacion =
        encontrada ??
        Presentacion(
          id: vendida.presentacionId ?? 0,
          nombre: vendida.presentacion,
          factor: vendida.unidadesBase / vendida.cantidad,
        );
    final importe = vendida.importe ?? 0;
    // Al cobrar de nuevo, el descuento o el regalo van como lo que eran.
    final traeRebaja = !conservar && puedeDescontar && vendida.descuento > 0;
    final regalo = traeRebaja && vendida.regalo;
    final descuento = traeRebaja && !vendida.regalo
        ? Descuento(TipoDescuento.monto, vendida.descuento)
        : null;
    // El precio de lista de cada una, antes del descuento.
    final lista =
        (importe + (traeRebaja ? vendida.descuento : 0)) / vendida.cantidad;
    final cobrado = importe / vendida.cantidad;
    final precioPropio = traeRebaja ? lista : cobrado;

    lineas.add(
      vendida.suelto
          ? LineaVenta.suelta(
              producto: producto,
              presentacion: presentacion,
              cantidad: vendida.unidadesBase,
              suelto: PedidoSuelto(ModoSuelto.medida, vendida.unidadesBase),
              importe: traeRebaja ? importe + vendida.descuento : importe,
              lineaId: conservar ? vendida.id : null,
              descuento: descuento,
              regalo: regalo,
            )
          : LineaVenta(
              producto: producto,
              presentacion: presentacion,
              cantidad: vendida.cantidad,
              precio:
                  conservar ||
                      (puedeRebajar &&
                          (precioPropio - presentacion.precioVenta).abs() >
                              0.001)
                  ? precioPropio
                  : null,
              lineaId: conservar ? vendida.id : null,
              descuento: descuento,
              regalo: regalo,
            ),
    );
  }

  return (lineas: lineas, faltan: faltan);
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
