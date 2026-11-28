/// Prueba contra un servidor de verdad con la bodega de prueba. Solo corre si
/// se le dan los datos:
///
///     flutter test test/servidor_real_test.dart
///       --dart-define=PRUEBA_URL=http://bodega.test/api
///       --dart-define=PRUEBA_CLAVE=...
library;

import 'package:app_bodega/core/network/api_client.dart';
import 'package:app_bodega/core/network/api_exception.dart';
import 'package:app_bodega/core/utils/referencia.dart';
import 'package:app_bodega/data/api/sesion_api.dart';
import 'package:app_bodega/data/repositorios.dart';
import 'package:app_bodega/domain/entities/lineas.dart';
import 'package:app_bodega/domain/entities/venta.dart';
import 'package:app_bodega/domain/logic/medidas.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/servidor_falso.dart' show AlmacenEnMemoria;

const _url = String.fromEnvironment('PRUEBA_URL');
const _clave = String.fromEnvironment('PRUEBA_CLAVE');

void main() {
  final omitir = _url.isEmpty || _clave.isEmpty
      ? 'Faltan PRUEBA_URL y PRUEBA_CLAVE.'
      : null;

  Future<(SesionApi, Repositorios)> ingresar(String email) async {
    final api = ApiClient(
      almacen: AlmacenEnMemoria(),
      servidorPorDefecto: _url,
    );
    final sesion = SesionApi(api);
    await sesion.ingresar(email, _clave);
    return (sesion, Repositorios.api(api));
  }

  test('el dueño compra, vende y administra', () async {
    final (sesion, datos) = await ingresar('dueno@bodega.test');
    expect(sesion.usuario!.esDueno, isTrue);

    await datos.catalogo.cargar();
    expect(datos.catalogo.error, isNull);
    final hallazgo = (await datos.catalogo.buscarPorCodigo('7750000000021'))!;
    final antes = hallazgo.producto.stock;

    final compra = LineaCompra(
      producto: hallazgo.producto,
      presentacion: hallazgo.presentacion,
      cantidad: 1,
      costoUnitario: 220,
    );
    expect((await datos.compras.cotizar([compra])).total, 220);
    final referencia = nuevaReferencia();
    await datos.compras.registrar([compra], referencia: referencia);
    // Repetirla no la registra otra vez.
    await datos.compras.registrar([compra], referencia: referencia);
    expect(datos.catalogo.producto(hallazgo.producto.id)!.stock, antes + 10);

    final granel = datos.catalogo.productos.firstWhere(
      (p) => presentacionSuelta(p) != null,
    );
    final pedido = LineaVenta.suelta(
      producto: granel,
      presentacion: presentacionSuelta(granel)!,
      cantidad: 0,
      suelto: const PedidoSuelto(ModoSuelto.chica, 250),
      importe: 0,
    );
    final cotizada = await datos.ventas.cotizar([pedido]);
    expect(cotizada.lineas.single.unidadesBase, 0.25);

    final venta = await datos.ventas.cobrar(
      [pedido],
      const Pago(MedioPago.efectivo, recibido: 10),
      referencia: nuevaReferencia(),
    );
    expect(venta.total, cotizada.total);
    expect(venta.vuelto, closeTo(10 - cotizada.total, 0.001));
    expect(venta.ganancia, isNotNull);
    expect(datos.ventas.ventas.map((v) => v.id), contains(venta.id));
    expect(await datos.catalogo.movimientos(granel.id), isNotEmpty);

    expect(await datos.acceso.permisos(), isNotEmpty);
    expect((await datos.acceso.usuarios()).first.esDueno, isTrue);
    await datos.acceso.roles();
    await sesion.salir();
  }, skip: omitir);

  test('el vendedor vende sin ver costos ni administrar', () async {
    final (sesion, datos) = await ingresar('vendedor@bodega.test');
    expect(sesion.usuario!.puede('compras.crear'), isFalse);

    await datos.catalogo.cargar();
    expect(datos.catalogo.productos.first.costoPromedio, isNull);
    await datos.ventas.cargar();
    expect(datos.ventas.error, isNull);
    expect(datos.ventas.resumen.ganancia, isNull);

    for (final prohibido in [datos.acceso.roles, datos.acceso.usuarios]) {
      await expectLater(
        prohibido(),
        throwsA(isA<ApiException>().having((e) => e.estado, 'estado', 403)),
      );
    }
    await sesion.salir();
  }, skip: omitir);
}
