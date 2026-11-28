import 'package:app_bodega/data/catalogo_demo.dart';
import 'package:app_bodega/data/ventas_demo.dart';
import 'package:app_bodega/domain/entities/producto.dart';
import 'package:app_bodega/domain/entities/venta.dart';
import 'package:app_bodega/domain/logic/reglas_inventario.dart';
import 'package:app_bodega/domain/logic/venta.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late CatalogoDemo catalogo;
  late VentasDemo ventas;

  setUp(() {
    catalogo = CatalogoDemo();
    ventas = VentasDemo(catalogo);
  });

  Producto granel() => catalogo.producto(1);

  LineaVenta galletas(double cantidad) {
    final caja = catalogo.producto(3).presentaciones.last;
    return LineaVenta(
      productoId: 3,
      presentacion: caja,
      cantidad: cantidad,
      precio: caja.precioVenta,
    );
  }

  LineaVenta pesada(double kilos, double importe) => LineaVenta.suelta(
    productoId: 1,
    presentacion: presentacionSuelta(granel())!,
    cantidad: kilos,
    importe: importe,
  );

  LineaVenta saco(double cantidad) => LineaVenta(
    productoId: 1,
    presentacion: granel().presentaciones.firstWhere((p) => p.factor == 50),
    cantidad: cantidad,
    precio: 185,
  );

  Matcher falla(String texto) => throwsA(
    isA<ErrorInventario>().having((e) => e.mensaje, 'mensaje', contains(texto)),
  );

  test('los empaques iguales se juntan y cada pesada va aparte', () {
    var carrito = agregarAlCarrito([], galletas(1));
    carrito = agregarAlCarrito(carrito, galletas(1));
    carrito = agregarAlCarrito(carrito, pesada(0.25, 1.2));
    carrito = agregarAlCarrito(carrito, pesada(0.25, 1.2));

    expect(carrito, hasLength(3));
    expect(carrito.first.cantidad, 2);
    expect(totalDe(carrito), 70.4);
  });

  test('cobrar descuenta el stock, da el vuelto y la ganancia', () {
    final venta = ventas.cobrar([
      galletas(1),
      pesada(0.25, 1.2),
    ], const Pago(MedioPago.efectivo, recibido: 50));

    expect(venta.numero, 'NV-000001');
    expect(venta.total, 35.2);
    expect(venta.vuelto, 14.8);
    // Caja: 34 - 48 × 0.5625; pesada: 1.20 - 0.25 × 3.30.
    expect(venta.ganancia, closeTo(7.37, 0.011));
    expect(venta.detalle.map((d) => d.cantidad), ['1 × Caja x 48', '250 g']);
    expect(catalogo.producto(3).stock, 168);
    expect(granel().stock, 137.25);
    expect(ventas.ventas.single, venta);
  });

  test('si el pago no alcanza no se toca el stock', () {
    expect(
      () => ventas.cobrar([
        galletas(1),
      ], const Pago(MedioPago.efectivo, recibido: 20)),
      falla('Faltan S/ 14.00'),
    );
    expect(
      () => ventas.cobrar([galletas(1)], const Pago(MedioPago.fiado)),
      falla('fiado'),
    );

    expect(catalogo.producto(3).stock, 216);
    expect(ventas.ventas, isEmpty);
  });

  test('si una línea no alcanza no se vende ninguna', () {
    // Dos sacos caben solos (137.5 kg); con 40 kg sueltos ya no.
    expect(
      () => ventas.cobrar([
        galletas(1),
        saco(2),
        pesada(40, 168),
      ], const Pago(MedioPago.yape)),
      falla('Arroz Costeño a granel:'),
    );

    expect(catalogo.producto(3).stock, 216);
    expect(granel().stock, 137.5);
    expect(
      () => ventas.cobrar([], const Pago(MedioPago.yape)),
      falla('Agrega'),
    );
  });

  test('el fiado queda a nombre de quien se lo lleva', () {
    final venta = ventas.cobrar([
      galletas(2),
    ], const Pago(MedioPago.fiado, cliente: 'Rosa'));

    expect(venta.pago.cliente, 'Rosa');
    expect(venta.vuelto, 0);
    expect(ventasDelDia(ventas.ventas, DateTime.now()), hasLength(1));
    expect(ventasDelDia(ventas.ventas, DateTime(2000)), isEmpty);
  });

  test('se puede pedir por kilos, gramos o monto', () {
    expect(pesarSuelto(granel(), ModoSuelto.medida, 0.5).cobro.importe, 2.2);
    expect(pesarSuelto(granel(), ModoSuelto.chica, 300).unidades, 0.3);
    expect(pesarSuelto(granel(), ModoSuelto.monto, 2).unidades, 0.476);
    expect(
      () => pesarSuelto(granel(), ModoSuelto.chica, 2.5),
      falla('gramos enteros'),
    );
  });
}
