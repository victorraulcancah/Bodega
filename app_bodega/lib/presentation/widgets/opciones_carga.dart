import '../../core/utils/format.dart';
import '../../domain/entities/lineas.dart';
import '../../domain/entities/producto.dart';
import '../../domain/logic/medidas.dart';

/// Una forma de agregar un producto desde el buscador: "Saco 50 kg" o, en lo
/// que se pesa, kilos, gramos o un monto en soles.
class OpcionCarga {
  final Presentacion presentacion;

  /// Cómo se pide lo suelto; null en los empaques y unidades.
  final ModoSuelto? suelto;

  /// Corto: es lo que cabe en el campo ya elegido.
  final String nombre;

  /// Lo que se lee con la lista abierta, donde hay más ancho.
  final String enLista;

  /// El precio que se muestra en la tarjeta; null cuando no se vende.
  final String? precio;

  /// El nombre del campo de al lado ("Cant.", "Gramos").
  final String campo;

  /// Con qué cantidad empieza.
  final double inicial;

  const OpcionCarga({
    required this.presentacion,
    required this.nombre,
    String? enLista,
    this.precio,
    this.suelto,
    this.campo = 'Cant.',
    this.inicial = 1,
  }) : enLista = enLista ?? nombre;

  String get clave => '${presentacion.id}-${suelto?.name ?? 'entero'}';

  /// A cuántas unidades base equivale lo que se cuenta.
  double get factor => suelto == null ? presentacion.factor : 1;
}

/// Las formas de vender un producto, primero lo suelto.
List<OpcionCarga> opcionesDeVenta(Producto producto) {
  final suelta = presentacionSuelta(producto);
  final unidad = producto.unidadBase;
  final chica = medidaChica(unidad);
  final porMedida = suelta == null
      ? null
      : '${formatMoney(suelta.precioVenta)} por ${unidad.simbolo}';

  return [
    if (suelta != null) ...[
      OpcionCarga(
        presentacion: suelta,
        suelto: ModoSuelto.medida,
        nombre: '${unidad.nombre}s sueltos',
        precio: porMedida,
        campo: unidad.simbolo,
      ),
      OpcionCarga(
        presentacion: suelta,
        suelto: ModoSuelto.chica,
        nombre: '${chica.nombre} sueltos',
        precio: porMedida,
        campo: chica.nombre,
        inicial: chica.porUnidad / 4,
      ),
      OpcionCarga(
        presentacion: suelta,
        suelto: ModoSuelto.monto,
        nombre: 'Por monto en soles',
        precio: porMedida,
        campo: 'S/',
        inicial: 2,
      ),
    ],
    for (final p in producto.presentaciones)
      // En lo que se pesa, las fracciones salen de lo suelto.
      if (p.seVende &&
          p.precioVenta > 0 &&
          p.id != suelta?.id &&
          (suelta == null || p.factor > 1))
        OpcionCarga(
          presentacion: p,
          nombre: p.nombre,
          enLista: '${p.nombre} · ${formatMoney(p.precioVenta)}',
          precio: '${formatMoney(p.precioVenta)} · ${p.nombre}',
        ),
  ];
}

/// En qué puede llegar un producto: todo menos las fracciones. Primero como se
/// suele comprar.
List<OpcionCarga> opcionesDeCompra(Producto producto) {
  final posibles = producto.presentaciones.where((p) => p.factor >= 1);

  return [
    for (final seCompra in [true, false])
      for (final p in posibles)
        if (p.seCompra == seCompra)
          OpcionCarga(presentacion: p, nombre: p.nombre),
  ];
}
