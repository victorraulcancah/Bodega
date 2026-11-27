import 'package:app_bodega/data/catalogo_demo.dart';
import 'package:app_bodega/domain/entities/producto.dart';
import 'package:app_bodega/domain/logic/reglas_inventario.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const kilo = Presentacion(id: 1, nombre: 'Kilo', factor: 1, precioVenta: 4.2);
  const saco = Presentacion(
    id: 2,
    nombre: 'Saco 50 kg',
    factor: 50,
    seCompra: true,
    precioVenta: 185,
  );

  const arroz = Producto(
    nombre: 'Arroz',
    categoria: 'Abarrotes',
    unidadBase: UnidadBase.kilogramo,
    presentaciones: [kilo, saco],
  );

  test('comprar un saco ingresa kilos y fija el costo por kilo', () {
    final r = registrarCompra(arroz, saco, 1, 165);

    expect(r.producto.stock, 50);
    expect(r.producto.costoPromedio, 3.3);
    expect(r.movimiento.unidadesBase, 50);
  });

  test('una compra más cara promedia el costo según lo que hay', () {
    final primero = registrarCompra(arroz, saco, 1, 150).producto; // 3.00
    final segundo = registrarCompra(primero, saco, 3, 540).producto; // 3.60

    expect(segundo.stock, 200);
    expect(segundo.costoPromedio, 3.45);
  });

  test('vender por kilo descuenta del saco y calcula la ganancia', () {
    final conStock = registrarCompra(arroz, saco, 1, 165).producto;

    final r = registrarVenta(conStock, kilo, 2.5);

    expect(r.producto.stock, 47.5);
    expect(r.movimiento.importe, 10.5);
    expect(r.movimiento.ganancia, 2.25);
    // El costo no cambia al vender.
    expect(r.producto.costoPromedio, 3.3);
  });

  test('no se puede vender más de lo que hay', () {
    final conStock = registrarCompra(arroz, saco, 1, 165).producto;

    expect(
      () => registrarVenta(conStock, saco, 2),
      throwsA(isA<ErrorInventario>()),
    );
  });

  test('solo lo suelto a granel admite decimales', () {
    final conStock = registrarCompra(arroz, saco, 2, 330).producto;

    expect(registrarVenta(conStock, kilo, 0.125).producto.stock, 99.875);
    expect(
      () => registrarVenta(conStock, saco, 0.5),
      throwsA(isA<ErrorInventario>()),
    );
    expect(
      () => registrarCompra(conStock, kilo, 1, 3),
      throwsA(isA<ErrorInventario>()),
      reason: 'El kilo no está marcado para comprar.',
    );
  });

  test('muchas ventas con decimales dejan el stock exacto en cero', () {
    var producto = registrarCompra(arroz, saco, 1, 165).producto;

    for (var i = 0; i < 500; i++) {
      producto = registrarVenta(producto, kilo, 0.1).producto;
    }

    expect(producto.stock, 0);
  });

  test('describe el stock en empaques y sobrante, y da el margen', () {
    final p = registrarCompra(arroz, saco, 3, 495).producto;
    final vendido = registrarVenta(p, kilo, 12.5).producto;

    expect(describirStock(vendido), '2 × Saco 50 kg + 37.5 kg');
    expect(describirStock(p), '3 × Saco 50 kg');
    expect(margenDe(p, kilo), closeTo(0.2727, 0.001));
    expect(costoDe(p, saco), 165);
  });

  test('la demo trae los tres casos y permite crear clasificaciones', () {
    final catalogo = CatalogoDemo();

    expect(catalogo.productos, hasLength(3));
    expect(catalogo.productos[2].stock, 216); // 5 cajas de 48 menos 4 six pack

    catalogo
      ..agregarMarca('Molitalia')
      ..agregarMarca('Ambrosoli', padre: 'Molitalia')
      ..agregarMarca('molitalia');

    expect(catalogo.marcas.where((m) => m.nombre == 'Molitalia'), hasLength(1));
    expect(catalogo.marcas.last.hijas, ['Ambrosoli']);
  });

  test('un producto necesita nombre único, precio y forma de compra', () {
    final catalogo = CatalogoDemo();
    Producto nuevo(String nombre, List<Presentacion> presentaciones) =>
        Producto(
          nombre: nombre,
          categoria: 'Abarrotes',
          unidadBase: UnidadBase.kilogramo,
          presentaciones: presentaciones,
        );

    expect(
      () => catalogo.crear(nuevo('arroz costeño a granel', [kilo, saco])),
      throwsA(isA<ErrorInventario>()),
    );
    expect(
      () => catalogo.crear(nuevo('Sin compra', [kilo])),
      throwsA(isA<ErrorInventario>()),
    );
    expect(catalogo.crear(nuevo('Menestra', [kilo, saco])).id, greaterThan(0));
  });
}
