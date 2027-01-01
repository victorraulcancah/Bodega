import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/paginas.dart';
import '../../core/utils/format.dart';
import '../../domain/entities/cotizacion.dart';
import '../../domain/entities/facturacion.dart';
import '../../domain/entities/lineas.dart';
import '../../domain/entities/venta.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../../domain/repositories/ventas_repository.dart';
import 'mapeos.dart';

class VentasApi extends ChangeNotifier implements VentasRepository {
  VentasApi(this._api, this._catalogo, {this.alCobrar});

  /// Cuando se espera la respuesta de SUNAT.
  static const _esperaSunat = Duration(seconds: 75);

  /// Lo que más hay que poner al día tras una venta (la caja).
  final Future<void> Function()? alCobrar;

  final ApiClient _api;
  final CatalogoRepository _catalogo;
  List<Venta> _ventas = [];
  ResumenVentas _resumen = const ResumenVentas();
  bool _cargando = false;
  String? _error;
  bool _cerrado = false;
  bool _hayMas = false;

  /// Cuántas páginas de hoy se están viendo.
  int _paginas = 1;

  @override
  List<Venta> get ventas => List.unmodifiable(_ventas);

  @override
  ResumenVentas get resumen => _resumen;

  @override
  bool get cargando => _cargando;

  @override
  String? get error => _error;

  @override
  bool get hayMas => _hayMas;

  @override
  Future<void> cargar() async {
    _cargando = true;
    _error = null;
    notifyListeners();

    try {
      // Las que ya se estaban viendo, para no acortarle la lista a nadie.
      var ventas = <Venta>[];
      ResumenVentas? resumen;
      var hayMas = false;
      for (var pagina = 1; pagina <= _paginas; pagina++) {
        final parte = await _deHoy(pagina);
        ventas = _juntar(ventas, parte.ventas);
        resumen ??= parte.resumen;
        hayMas = parte.ventas.length >= filasPorPagina;
        if (!hayMas) break;
      }
      _ventas = ventas;
      _resumen = resumen!;
      _hayMas = hayMas;
    } on ApiException catch (e) {
      _error = e.mensaje;
    } finally {
      _cargando = false;
      notifyListeners();
    }
  }

  Future<({List<Venta> ventas, ResumenVentas resumen})> _deHoy(int pagina) {
    final hoy = DateTime.now();
    return listar(hoy, hoy, pagina: pagina);
  }

  List<Venta> _juntar(List<Venta> antes, List<Venta> nuevas) {
    final ya = {for (final v in antes) v.id};
    return [...antes, ...nuevas.where((v) => ya.add(v.id))];
  }

  @override
  Future<void> cargarMas() async {
    final parte = await _deHoy(_paginas + 1);
    _paginas++;
    _ventas = _juntar(_ventas, parte.ventas);
    _hayMas = parte.ventas.length >= filasPorPagina;
    notifyListeners();
  }

  @override
  Future<Cotizacion> cotizar(
    List<LineaVenta> lineas, {
    Descuento? descuento,
  }) async {
    final respuesta = await _api.enviar('ventas/cotizar', {
      'lineas': lineas.map(lineaVentaAJson).toList(),
      if (descuento != null) 'descuento': descuentoAJson(descuento),
    });
    return cotizacionDe(respuesta['data'] as Json);
  }

  @override
  Future<Venta> cobrar(
    List<LineaVenta> lineas,
    Pago pago, {
    required String referencia,
    Descuento? descuento,
  }) async {
    final comprobante = pago.comprobante;
    final respuesta = await _api.enviar('ventas', {
      'referencia_externa': referencia,
      if (descuento != null) 'descuento': descuentoAJson(descuento),
      'medio_pago_id': pago.medio.id,
      if (pago.recibido != null) 'recibido': pago.recibido,
      if (pago.cliente != null) 'cliente': pago.cliente,
      if (pago.clienteId != null) 'cliente_id': pago.clienteId,
      if (comprobante != null) 'comprobante': comprobanteAJson(comprobante),
      'lineas': lineas.map(lineaVentaAJson).toList(),
    }, espera: comprobante == null ? null : _esperaSunat);
    final venta = ventaDe(respuesta['data'] as Json);

    // La venta ya quedó: si esto falla, se ve al recargar.
    await cargar();
    await alCobrar?.call();
    try {
      await _catalogo.refrescar(lineas.map((l) => l.producto.id));
    } on ApiException {
      return venta;
    }
    return venta;
  }

  @override
  Future<Venta> facturar(int ventaId, DatosComprobante datos) async {
    final respuesta = await _api.enviar('ventas/$ventaId/comprobante', {
      'comprobante': comprobanteAJson(datos),
    }, espera: _esperaSunat);
    final venta = ventaDe(respuesta['data'] as Json);

    await cargar();
    return venta;
  }

  @override
  Future<Venta> reenviar(Venta venta) async {
    final respuesta = await _api.enviar(
      'comprobantes/${venta.comprobante!.id}/enviar',
      const <String, Object>{},
      espera: _esperaSunat,
    );
    final enviada = venta.conComprobante(
      comprobanteDe(respuesta['data'] as Json),
    );

    await cargar();
    return enviada;
  }

  @override
  Future<Uint8List> pdf(int ventaId, FormatoPdf formato) =>
      _api.descargar('ventas/$ventaId/pdf', {'formato': formato.name});

  @override
  Future<Venta> detalle(int id) async {
    final respuesta = await _api.obtener('ventas/$id');
    return ventaDe(respuesta['data'] as Json);
  }

  @override
  Future<Venta> anular(Venta venta, String motivo) async {
    final respuesta = await _api.enviar('ventas/${venta.id}/anular', {
      'motivo': motivo,
    }, espera: _esperaSunat);
    final anulada = ventaDe(respuesta['data'] as Json);

    // Ya quedó anulada: si esto falla, se ve al recargar.
    await cargar();
    await alCobrar?.call();
    try {
      await _catalogo.cargar();
    } on ApiException {
      return anulada;
    }
    return anulada;
  }

  @override
  Future<({List<Venta> ventas, ResumenVentas resumen})> listar(
    DateTime desde,
    DateTime hasta, {
    int pagina = 1,
  }) async {
    final respuesta = await _api.obtener('ventas', {
      'desde': fechaApi(desde),
      'hasta': fechaApi(hasta),
      'por_pagina': '$filasPorPagina',
      'page': '$pagina',
    });
    return (
      ventas: lista(respuesta['data']).map(ventaDe).toList(),
      resumen: resumenDe(respuesta['resumen'] as Json),
    );
  }

  @override
  Future<({List<Venta> ventas, ResumenVentas resumen})> deCliente(
    int clienteId,
    DateTime dia,
  ) async {
    final respuesta = await _api.obtener('ventas/de-cliente/$clienteId', {
      'fecha': fechaApi(dia),
    });
    return (
      ventas: lista(respuesta['data']).map(ventaDe).toList(),
      resumen: resumenDe(respuesta['resumen'] as Json),
    );
  }

  @override
  Future<Cotizacion> cotizarCambio(int ventaId, List<LineaVenta> lineas) async {
    final respuesta = await _api.enviar('ventas/$ventaId/cotizar', {
      'lineas': lineas.map(lineaVentaAJson).toList(),
    });
    return cotizacionDe(respuesta['data'] as Json);
  }

  @override
  Future<Venta> editar(
    Venta venta,
    List<LineaVenta> lineas,
    Pago pago, {
    required String referencia,
  }) async {
    final respuesta = await _api.reemplazar('ventas/${venta.id}', {
      'referencia_externa': referencia,
      'medio_pago_id': pago.medio.id,
      if (pago.recibido != null) 'recibido': pago.recibido,
      if (pago.cliente != null) 'cliente': pago.cliente,
      if (pago.clienteId != null) 'cliente_id': pago.clienteId,
      'mover_caja': pago.moverCaja,
      'lineas': lineas.map(lineaVentaAJson).toList(),
    });
    final nueva = ventaDe(respuesta['data'] as Json);

    // Ya quedó corregida: si esto falla, se ve al recargar.
    await cargar();
    await alCobrar?.call();
    try {
      await _catalogo.cargar();
    } on ApiException {
      return nueva;
    }
    return nueva;
  }

  @override
  void notifyListeners() {
    // Una respuesta puede llegar después de cerrar la sesión.
    if (!_cerrado) super.notifyListeners();
  }

  @override
  void dispose() {
    _cerrado = true;
    super.dispose();
  }
}
