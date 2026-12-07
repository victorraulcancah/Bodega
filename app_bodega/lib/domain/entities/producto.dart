/// La unidad en la que se cuenta el stock de un producto: la más pequeña que se
/// vende. Los sacos, cajas o fardos son [Presentacion]es sobre ella. Los
/// nombres coinciden con los de la API.
enum UnidadBase {
  unidad('Unidad', 'und', 'NIU', false),
  kilogramo('Kilo', 'kg', 'KGM', true),
  litro('Litro', 'L', 'LTR', true),
  metro('Metro', 'm', 'MTR', true);

  const UnidadBase(
    this.nombre,
    this.simbolo,
    this.codigoSunat,
    this.fraccionable,
  );

  final String nombre;
  final String simbolo;

  /// Código de unidad para boletas y facturas.
  final String codigoSunat;

  /// Si se puede vender en decimales (1.250 kg).
  final bool fraccionable;
}

/// Cómo se declara el producto ante SUNAT. Los nombres coinciden con la API.
enum TipoIgv {
  gravado('Con IGV'),
  exonerado('Exonerado'),
  inafecto('Inafecto');

  const TipoIgv(this.nombre);

  final String nombre;
}

/// Los empaques más comunes, con su código SUNAT.
enum TipoEmpaque {
  saco('Saco', 'SA', pesoUsual: 50),
  quintal('Quintal', 'NIU', pesoUsual: 46, soloPeso: true),
  medioQuintal('½ quintal', 'NIU', pesoUsual: 23, soloPeso: true),
  arroba('Arroba', 'NIU', pesoUsual: 11.5, soloPeso: true),
  caja('Caja', 'BX'),
  fardo('Fardo', 'BE'),
  paquete('Paquete', 'PK'),
  display('Display', 'NIU'),
  sixPack('Six pack', 'PK'),
  docena('Docena', 'DZN'),
  otro('Otro', 'NIU');

  const TipoEmpaque(
    this.nombre,
    this.codigoSunat, {
    this.pesoUsual,
    this.soloPeso = false,
  });

  final String nombre;
  final String codigoSunat;

  /// Kilos que suele traer; se propone y se puede cambiar.
  final double? pesoUsual;

  /// Medidas de peso: solo tienen sentido en productos por kilo.
  final bool soloPeso;
}

/// Una forma de comprar o vender el producto: "Saco 50 kg", "Caja x 48".
class Presentacion {
  final int id;
  final String nombre;
  final String codigoSunat;

  /// Cuántas unidades base contiene. 50 para un saco de 50 kg.
  final double factor;

  final bool seCompra;
  final bool seVende;
  final double precioVenta;
  final String? codigoBarras;

  const Presentacion({
    required this.id,
    required this.nombre,
    required this.factor,
    this.codigoSunat = 'NIU',
    this.seCompra = false,
    this.seVende = true,
    this.precioVenta = 0,
    this.codigoBarras,
  });

  /// La presentación de la propia unidad base ("Kilo", "Unidad").
  bool get esBase => factor == 1;
}

/// Un producto y una de sus presentaciones: a lo que apunta un código de barras.
typedef Hallazgo = ({Producto producto, Presentacion presentacion});

class Producto {
  final int id;
  final String nombre;
  final String? marca;
  final String? submarca;
  final String categoria;
  final String? subcategoria;
  final UnidadBase unidadBase;
  final List<Presentacion> presentaciones;

  /// Existencias, siempre en la unidad base.
  final double stock;

  /// Costo promedio ponderado de una unidad base. null: sin permiso de verlo.
  final double? costoPromedio;
  final TipoIgv tipoIgv;

  const Producto({
    required this.id,
    required this.nombre,
    required this.categoria,
    required this.unidadBase,
    required this.presentaciones,
    this.marca,
    this.submarca,
    this.subcategoria,
    this.stock = 0,
    this.costoPromedio,
    this.tipoIgv = TipoIgv.gravado,
  });

  /// El mismo producto como quedaría con otro stock (vistas previas).
  Producto conStock(double nuevo) => Producto(
    id: id,
    nombre: nombre,
    marca: marca,
    submarca: submarca,
    categoria: categoria,
    subcategoria: subcategoria,
    unidadBase: unidadBase,
    presentaciones: presentaciones,
    stock: nuevo,
    costoPromedio: costoPromedio,
    tipoIgv: tipoIgv,
  );
}

/// Los datos para crear o cambiar un producto.
class NuevoProducto {
  final String nombre;
  final int categoriaId;
  final int? subcategoriaId;
  final int? marcaId;
  final int? submarcaId;
  final UnidadBase unidadBase;
  final TipoIgv tipoIgv;

  /// Un `id` positivo es una presentación que ya existe; las nuevas van con uno
  /// negativo.
  final List<Presentacion> presentaciones;

  const NuevoProducto({
    required this.nombre,
    required this.categoriaId,
    required this.unidadBase,
    required this.presentaciones,
    this.subcategoriaId,
    this.marcaId,
    this.submarcaId,
    this.tipoIgv = TipoIgv.gravado,
  });
}

enum TipoClasificacion { marca, categoria }

/// Una marca con sus submarcas, o una categoría con sus subcategorías.
class Clasificacion {
  final int id;
  final String nombre;
  final List<Clasificacion> hijas;

  const Clasificacion({
    required this.id,
    required this.nombre,
    this.hijas = const [],
  });
}

enum TipoMovimiento {
  compra('compra', 'Compra'),
  venta('venta', 'Venta'),
  anulacionVenta('anulacion_venta', 'Venta anulada'),
  anulacionCompra('anulacion_compra', 'Compra anulada'),
  ajuste('ajuste', 'Ajuste'),

  /// Lo que volvió porque se corrigió la venta.
  correccionVenta('correccion_venta', 'Venta corregida');

  const TipoMovimiento(this.clave, this.nombre);

  /// Como lo llama la API.
  final String clave;
  final String nombre;
}

/// Una línea del kardex.
class Movimiento {
  final TipoMovimiento tipo;
  final DateTime fecha;
  final String producto;
  final String presentacion;
  final double cantidad;

  /// Cuánto entró o salió, en unidades base.
  final double unidadesBase;

  /// Lo pagado en la compra o cobrado en la venta. null: sin permiso de verlo.
  final double? importe;

  /// Solo en las ventas: cobrado menos costo.
  final double? ganancia;

  final double stockResultante;

  /// Venta pesada o medida al momento (250 g), no un número de empaques.
  final bool suelto;

  /// Viene en las líneas de ventas y compras.
  final UnidadBase? unidad;

  /// Por qué se ajustó o anuló.
  final String? motivo;

  /// Con qué se puede volver a armar la línea de una venta.
  final int? id;
  final int? productoId;
  final int? presentacionId;

  /// En las ventas: lo que se rebajó, o lo que vale lo regalado.
  final double descuento;
  final bool regalo;

  const Movimiento({
    required this.tipo,
    required this.fecha,
    required this.producto,
    required this.presentacion,
    required this.cantidad,
    required this.unidadesBase,
    required this.importe,
    required this.stockResultante,
    this.ganancia,
    this.suelto = false,
    this.unidad,
    this.motivo,
    this.id,
    this.productoId,
    this.presentacionId,
    this.descuento = 0,
    this.regalo = false,
  });

  /// Lo que sumó (o restó, en negativo) al stock.
  double get cambio => switch (tipo) {
    TipoMovimiento.venta || TipoMovimiento.anulacionCompra => -unidadesBase,
    // El ajuste ya viene con su signo.
    _ => unidadesBase,
  };
}
