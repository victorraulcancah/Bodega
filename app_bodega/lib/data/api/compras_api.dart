import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../domain/entities/cotizacion.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/entities/lineas.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../../domain/repositories/compras_repository.dart';
import 'mapeos.dart';

class ComprasApi implements ComprasRepository {
  ComprasApi(this._api, this._catalogo);

  final ApiClient _api;
  final CatalogoRepository _catalogo;

  @override
  Future<Cotizacion> cotizar(List<LineaCompra> lineas) async {
    final respuesta = await _api.enviar('compras/cotizar', {
      'lineas': lineas.map(lineaCompraAJson).toList(),
    });
    return cotizacionDe(respuesta['data'] as Json);
  }

  @override
  Future<void> registrar(
    List<LineaCompra> lineas, {
    required String referencia,
    int? proveedorId,
    bool credito = false,
    DateTime? vence,
    int? medioId,
    bool deCaja = false,
    bool porRecibir = false,
  }) async {
    await _api.enviar('compras', {
      'referencia_externa': referencia,
      'proveedor_id': ?proveedorId,
      if (credito) 'credito': true,
      if (credito && vence != null) 'vence': fechaApi(vence),
      'medio_pago_id': ?medioId,
      if (deCaja) 'de_caja': true,
      if (porRecibir) 'por_recibir': true,
      'lineas': lineas.map(lineaCompraAJson).toList(),
    });

    // La compra ya quedó: si esto falla, se ve al recargar.
    try {
      await _catalogo.refrescar(lineas.map((l) => l.producto.id));
    } on ApiException {
      return;
    }
  }

  @override
  Future<List<Compra>> listar(DateTime desde, DateTime hasta) async {
    final respuesta = await _api.obtener('compras', {
      'desde': fechaApi(desde),
      'hasta': fechaApi(hasta),
      'por_pagina': '100',
    });
    return lista(respuesta['data']).map(compraDe).toList();
  }

  @override
  Future<List<Compra>> pendientes() async {
    final respuesta = await _api.obtener('compras', {
      'por_recibir': '1',
      'por_pagina': '100',
    });
    return lista(respuesta['data']).map(compraDe).toList();
  }

  @override
  Future<Compra> recibir(int id) async {
    final respuesta = await _api.enviar('compras/$id/recibir', {});

    try {
      await _catalogo.cargar();
    } on ApiException {
      // Ya quedó recibida.
    }
    return compraDe(respuesta['data'] as Json);
  }

  @override
  Future<Compra> anular(int id, String motivo) async {
    final respuesta = await _api.enviar('compras/$id/anular', {
      'motivo': motivo,
    });

    try {
      await _catalogo.cargar();
    } on ApiException {
      // Ya quedó anulada.
    }
    return compraDe(respuesta['data'] as Json);
  }
}
