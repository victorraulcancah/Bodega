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
import 'package:app_bodega/domain/entities/caja.dart';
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

    // La caja: se abre (si no lo está) para que la venta entre en el turno.
    await datos.caja.cargar();
    expect(datos.caja.error, isNull);
    if (datos.caja.actual == null) await datos.caja.abrir(20);
    final turno = datos.caja.actual!;
    await datos.caja.mover(
      turno.id,
      TipoCaja.ingreso,
      5,
      'Prueba automática',
      referencia: nuevaReferencia(),
    );
    final antesDeVender = datos.caja.actual!.esperado;
    expect(antesDeVender, closeTo(turno.esperado + 5, 0.001));

    final medios = await datos.medios.listar();
    final efectivo = medios.firstWhere((m) => m.tipo == TipoPago.efectivo);
    final venta = await datos.ventas.cobrar(
      [pedido],
      Pago(efectivo, recibido: 10),
      referencia: nuevaReferencia(),
    );
    // Solo lo cobrado queda en el cajón, no lo recibido.
    expect(
      datos.caja.actual!.esperado,
      closeTo(antesDeVender + venta.total, 0.001),
    );
    expect(venta.total, cotizada.total);
    expect(venta.vuelto, closeTo(10 - cotizada.total, 0.001));
    expect(venta.ganancia, isNotNull);
    expect(datos.ventas.ventas.map((v) => v.id), contains(venta.id));
    expect(await datos.catalogo.movimientos(granel.id), isNotEmpty);

    final cerrada = await datos.caja.cerrar(
      turno.id,
      datos.caja.actual!.esperado,
      observacion: 'Prueba automática',
    );
    expect(cerrada.diferencia, 0);
    expect(datos.caja.actual, isNull);
    expect((await datos.caja.historial()).first.id, turno.id);
    expect((await datos.caja.detalle(turno.id)).movimientos, isNotEmpty);
    expect(await datos.medios.listar(todos: true), hasLength(greaterThan(3)));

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
    expect(await datos.medios.listar(), isNotEmpty);
    await expectLater(
      datos.caja.historial(),
      throwsA(isA<ApiException>().having((e) => e.estado, 'estado', 403)),
    );

    for (final prohibido in [datos.acceso.roles, datos.acceso.usuarios]) {
      await expectLater(
        prohibido(),
        throwsA(isA<ApiException>().having((e) => e.estado, 'estado', 403)),
      );
    }
    await sesion.salir();
  }, skip: omitir);
}
