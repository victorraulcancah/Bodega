import 'dart:typed_data';

import '../../core/network/api_client.dart';
import '../../core/utils/format.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/entities/resumen_dashboard.dart';
import '../../domain/repositories/contactos_repository.dart';
import '../../domain/repositories/cuentas_repository.dart';
import '../../domain/repositories/reportes_repository.dart';
import 'mapeos.dart';

class ContactosApi implements ContactosRepository {
  ContactosApi(this._api);

  final ApiClient _api;

  @override
  Future<List<Contacto>> listar(TipoContacto tipo) async {
    final respuesta = await _api.obtener(tipo.ruta, {'por_pagina': '200'});
    return lista(respuesta['data']).map(contactoDe).toList();
  }

  @override
  Future<Contacto> guardar(
    TipoContacto tipo, {
    int? id,
    required String nombre,
    String? documento,
    String? telefono,
    String? direccion,
  }) async {
    final cuerpo = {
      'nombre': nombre,
      'documento': documento,
      'telefono': telefono,
      'direccion': direccion,
    };
    final respuesta = id == null
        ? await _api.enviar(tipo.ruta, cuerpo)
        : await _api.reemplazar('${tipo.ruta}/$id', cuerpo);
    return contactoDe(respuesta['data'] as Json);
  }

  @override
  Future<void> eliminar(TipoContacto tipo, int id) =>
      _api.eliminar('${tipo.ruta}/$id');
}

class CuentasApi implements CuentasRepository {
  CuentasApi(this._api, {this.alMover});

  /// Un abono puede tocar la caja: se vuelve a mirar.
  final Future<void> Function()? alMover;

  final ApiClient _api;

  @override
  Future<Cuentas> pendientes(TipoCuenta tipo) async =>
      _cuentas(await _api.obtener(tipo.ruta));

  @override
  Future<Cuentas> abonar(
    TipoCuenta tipo, {
    required int contactoId,
    required double monto,
    required int medioId,
    required String referencia,
    bool deCaja = false,
  }) async {
    final respuesta = await _api.enviar('${tipo.ruta}/${tipo.rutaAbono}', {
      'contacto_id': contactoId,
      'monto': monto,
      'medio_pago_id': medioId,
      'referencia_externa': referencia,
      if (tipo == TipoCuenta.pagar) 'de_caja': deCaja,
    });
    await alMover?.call();
    return _cuentas(respuesta);
  }

  @override
  Future<Cuentas> pagadas(TipoCuenta tipo) async =>
      _cuentas(await _api.obtener(tipo.ruta, {'estado': 'pagadas'}));

  @override
  Future<Cuentas> editarAbono(
    int abonoId, {
    required double monto,
    required int medioId,
    required String referencia,
    bool? deCaja,
    bool moverCaja = true,
  }) async {
    final respuesta = await _api.reemplazar('abonos/$abonoId', {
      'monto': monto,
      'medio_pago_id': medioId,
      'referencia_externa': referencia,
      'de_caja': ?deCaja,
      'mover_caja': moverCaja,
    });
    await alMover?.call();
    return _cuentas(respuesta);
  }

  @override
  Future<Cuentas> anularAbono(int abonoId) async {
    final respuesta = await _api.enviar(
      'abonos/$abonoId/anular',
      const <String, Object>{},
    );
    await alMover?.call();
    return _cuentas(respuesta);
  }

  @override
  Future<Cuentas> nuevaDeuda({
    required int proveedorId,
    required String concepto,
    required double monto,
    DateTime? vence,
  }) async => _cuentas(
    await _api.enviar('cuentas-por-pagar/deudas', {
      'proveedor_id': proveedorId,
      'concepto': concepto,
      'monto': monto,
      if (vence != null) 'vence': fechaApi(vence),
    }),
  );

  @override
  Future<Cuentas> anularDeuda(int deudaId) async =>
      _cuentas(await _api.eliminar('cuentas-por-pagar/deudas/$deudaId'));

  Cuentas _cuentas(Json respuesta) => cuentasDe(respuesta['data'] as Json);

  EstadoCuenta _estado(Json respuesta) =>
      estadoCuentaDe(respuesta['data'] as Json);

  @override
  Future<EstadoCuenta> estado(int clienteId) async =>
      _estado(await _api.obtener('clientes/$clienteId/estado-de-cuenta'));

  @override
  Future<Uint8List> estadoPdf(int clienteId) =>
      _api.descargar('clientes/$clienteId/estado-de-cuenta/pdf', const {});

  @override
  Future<EstadoCuenta> anticipar(
    int clienteId, {
    required double monto,
    required int medioId,
    required String referencia,
  }) => _mover('clientes/$clienteId/anticipos', {
    'monto': monto,
    'medio_pago_id': medioId,
    'referencia_externa': referencia,
  });

  @override
  Future<EstadoCuenta> devolver(
    int clienteId, {
    required double monto,
    required int medioId,
    required String referencia,
    bool deCaja = true,
  }) => _mover('clientes/$clienteId/devoluciones', {
    'monto': monto,
    'medio_pago_id': medioId,
    'referencia_externa': referencia,
    'de_caja': deCaja,
  });

  Future<EstadoCuenta> _mover(String ruta, Json cuerpo) async {
    final respuesta = await _api.enviar(ruta, cuerpo);
    await alMover?.call();
    return _estado(respuesta);
  }

  @override
  Future<EstadoCuenta> fijarLinea(int clienteId, double? limite) async =>
      _estado(
        await _api.reemplazar('clientes/$clienteId/linea-de-credito', {
          'limite_credito': limite,
        }),
      );
}

class ReportesApi implements ReportesRepository {
  ReportesApi(this._api);

  final ApiClient _api;

  @override
  Future<ResumenDashboard> inicio() async {
    final respuesta = await _api.obtener('reportes/dashboard');
    return resumenDashboardDe(respuesta['data'] as Json);
  }

  @override
  Future<Ganancias> ganancias(DateTime desde, DateTime hasta) async {
    final respuesta = await _api.obtener('reportes/ganancias', {
      'desde': fechaApi(desde),
      'hasta': fechaApi(hasta),
    });
    return gananciasDe(respuesta['data'] as Json);
  }
}
