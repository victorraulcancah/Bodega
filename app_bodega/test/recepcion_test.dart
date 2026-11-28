import 'package:app_bodega/core/utils/barcode_check.dart';
import 'package:app_bodega/data/catalogo_demo.dart';
import 'package:app_bodega/domain/entities/producto.dart';
import 'package:app_bodega/domain/logic/recepcion.dart';
import 'package:app_bodega/domain/logic/reglas_inventario.dart';
import 'package:app_bodega/domain/logic/venta.dart';
import 'package:flutter_test/flutter_test.dart';

const _fardo = '7750000000021';
const _caja = '7750000000045';

void main() {
  late CatalogoDemo catalogo;

  setUp(() => catalogo = CatalogoDemo());

  Producto granel() => catalogo.producto(1);

  group('venta suelta', () {
    test('las fracciones usan su precio; el resto es proporcional', () {
      expect(cobrarSuelto(granel(), 0.25).importe, 1.2);
      expect(cobrarSuelto(granel(), 0.5).importe, 2.2);
      expect(cobrarSuelto(granel(), 0.3).importe, 1.2); // 1.26 hacia abajo
      expect(cobrarSuelto(granel(), 0.3, redondear: false).importe, 1.26);
      expect(cobrarSuelto(granel(), 0.75).importe, 3.1);
      expect(describirMedida(UnidadBase.kilogramo, 1.25), '1 kg 250 g');
    });

    test('pedir por monto despacha los gramos que alcanzan', () {
      final unidades = medidaPorMonto(granel(), 2);
      expect(unidades, 0.476);

      catalogo.despachar([
        LineaVenta.suelta(
          productoId: 1,
          presentacion: presentacionSuelta(granel())!,
          cantidad: unidades,
          importe: 2,
        ),
      ]);

      expect(granel().stock, 137.024);
      expect(catalogo.movimientos(1).first.suelto, isTrue);
    });

    test('el medio quintal se vende entero y descuenta 23 kilos', () {
      final medio = granel().presentaciones.firstWhere((p) => p.factor == 23);

      catalogo.despachar([
        LineaVenta(
          productoId: 1,
          presentacion: medio,
          cantidad: 1,
          precio: medio.precioVenta,
        ),
      ]);

      expect(granel().stock, 114.5);
      expect(catalogo.movimientos(1).first.ganancia, 12.1);
    });
  });

  group('códigos de barras', () {
    test('un código lleva a su producto y presentación', () {
      final hallazgo = catalogo.buscarPorCodigo(' $_caja ')!;

      expect(hallazgo.producto.nombre, 'Galleta Soda San Jorge');
      expect(hallazgo.presentacion.nombre, 'Caja x 48');
      expect(catalogo.buscarPorCodigo('000'), isNull);
      expect(catalogo.buscarPorCodigo(''), isNull);
    });

    test('los códigos de la demo tienen el dígito de control correcto', () {
      for (final producto in catalogo.productos) {
        for (final p in producto.presentaciones) {
          if (p.codigoBarras != null) {
            expect(isValidGtin(p.codigoBarras!), isTrue, reason: p.nombre);
          }
        }
      }
    });

    test('un código no puede estar en dos sitios', () {
      Producto nuevo(String uno, String otro) => Producto(
        nombre: 'Nuevo',
        categoria: 'Abarrotes',
        unidadBase: UnidadBase.unidad,
        presentaciones: [
          Presentacion(
            id: 1,
            nombre: 'Unidad',
            factor: 1,
            seCompra: true,
            precioVenta: 1,
            codigoBarras: uno,
          ),
          Presentacion(
            id: 2,
            nombre: 'Caja x 6',
            factor: 6,
            precioVenta: 5,
            codigoBarras: otro,
          ),
        ],
      );

      Matcher falla(String texto) => throwsA(
        isA<ErrorInventario>().having(
          (e) => e.mensaje,
          'mensaje',
          contains(texto),
        ),
      );

      expect(() => catalogo.crear(nuevo('1', _caja)), falla('ya es de'));
      expect(() => catalogo.crear(nuevo('1', '1')), falla('repetido'));
      expect(() => catalogo.asignarCodigo(1, 4, _fardo), falla('ya es de'));
      expect(catalogo.productos, hasLength(3));

      catalogo.asignarCodigo(1, 4, '999');
      expect(
        catalogo.buscarPorCodigo('999')!.presentacion.nombre,
        'Saco 50 kg',
      );
    });
  });

  group('recepción', () {
    test('leer dos veces suma uno y propone el último costo', () {
      final leido = catalogo.buscarPorCodigo(_fardo)!;

      final lineas = agregarLectura(agregarLectura([], leido), leido);

      expect(lineas, hasLength(1));
      expect(lineas.single.cantidad, 2);
      expect(lineas.single.costoUnitario, 220);
      expect(lineas.single.total, 440);
    });

    test('recibir sube el stock y promedia el costo', () {
      final fardo = catalogo.buscarPorCodigo(_fardo)!.presentacion;
      final caja = catalogo.buscarPorCodigo(_caja)!.presentacion;

      catalogo.recibir([
        LineaCompra(
          productoId: 2,
          presentacion: fardo,
          cantidad: 2,
          costoUnitario: 230,
        ),
        LineaCompra(
          productoId: 3,
          presentacion: caja,
          cantidad: 1,
          costoUnitario: 28,
        ),
      ]);

      expect(catalogo.producto(2).stock, 57);
      expect(catalogo.producto(2).costoPromedio, closeTo(22.350877, 0.000001));
      expect(catalogo.producto(3).stock, 264);
    });

    test('el mismo producto en dos presentaciones acumula las dos', () {
      final producto = catalogo.producto(2);

      catalogo.recibir([
        for (final p in producto.presentaciones)
          LineaCompra(
            productoId: 2,
            presentacion: p,
            cantidad: p.esBase ? 3 : 1,
            costoUnitario: p.esBase ? 23 : 220,
          ),
      ]);

      expect(catalogo.producto(2).stock, 50);
      expect(catalogo.movimientos(2).first.stockResultante, 50);
    });

    test('si una línea está mal no se guarda ninguna', () {
      final fardo = catalogo.buscarPorCodigo(_fardo)!.presentacion;
      final caja = catalogo.buscarPorCodigo(_caja)!.presentacion;
      LineaCompra linea(
        int id,
        Presentacion p,
        double cantidad,
        double costo,
      ) => LineaCompra(
        productoId: id,
        presentacion: p,
        cantidad: cantidad,
        costoUnitario: costo,
      );

      for (final mala in [linea(3, caja, 1, 0), linea(3, caja, 1.5, 28)]) {
        expect(
          () => catalogo.recibir([linea(2, fardo, 1, 220), mala]),
          throwsA(
            isA<ErrorInventario>().having(
              (e) => e.mensaje,
              'mensaje',
              startsWith('Galleta Soda San Jorge:'),
            ),
          ),
        );
      }

      expect(() => catalogo.recibir([]), throwsA(isA<ErrorInventario>()));
      expect(catalogo.producto(2).stock, 37);
      expect(catalogo.producto(3).stock, 216);
    });
  });
}
