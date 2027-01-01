import '../../core/network/api_client.dart';
import '../../core/paginas.dart';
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
    List<({int medioId, double monto})> pagos = const [],
    bool deCaja = false,
    bool porRecibir = false,
  }) async {
    await _api.enviar('compras', {
      'referencia_externa': referencia,
      'proveedor_id': ?proveedorId,
      if (credito) 'credito': true,
      if (credito && vence != null) 'vence': fechaApi(vence),
      'medio_pago_id': ?medioId,
      if (pagos.isNotEmpty)
        'pagos': [
          for (final p in pagos) {'medio_pago_id': p.medioId, 'monto': p.monto},
        ],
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
  Future<List<Compra>> listar(
    DateTime desde,
    DateTime hasta, {
    int pagina = 1,
  }) async {
    final respuesta = await _api.obtener('compras', {
      'desde': fechaApi(desde),
      'hasta': fechaApi(hasta),
      'por_pagina': '$filasPorPagina',
      'page': '$pagina',
    });
    return lista(respuesta['data']).map(compraDe).toList();
  }

  @override
  Future<List<Compra>> pendientes() async {
    // Las que faltan recibir se necesitan todas.
    final filas = await _api.obtenerTodo('compras', {'por_recibir': '1'});
    return filas.map(compraDe).toList();
  }

  @override
  Future<Compra> recibir(
    int id, {
    required String referencia,
    required Map<int, double> cantidades,
  }) => _cambiarStock('compras/$id/recibir', {
    'referencia_externa': referencia,
    'lineas': [
      for (final l in cantidades.entries)
        {'indice': l.key, 'cantidad': l.value},
    ],
  });

  @override
  Future<Compra> finalizar(int id, String motivo) async {
    final respuesta = await _api.enviar('compras/$id/finalizar', {
      'motivo': motivo,
    });
    return compraDe(respuesta['data'] as Json);
  }

  @override
  Future<Compra> devolver(
    int id, {
    required String referencia,
    required String motivo,
    required Map<int, double> cantidades,
  }) => _cambiarStock('compras/$id/devolver', {
    'referencia_externa': referencia,
    'motivo': motivo,
    'lineas': [
      for (final l in cantidades.entries)
        {'linea_id': l.key, 'cantidad': l.value},
    ],
  });

  @override
  Future<Compra> reembolso(
    int id, {
    required int medioId,
    bool aCaja = false,
  }) async {
    final respuesta = await _api.enviar('compras/$id/reembolso', {
      'medio_pago_id': medioId,
      if (aCaja) 'a_caja': true,
    });
    return compraDe(respuesta['data'] as Json);
  }

  Future<Compra> _cambiarStock(String ruta, Json cuerpo) async {
    final respuesta = await _api.enviar(ruta, cuerpo);

    try {
      await _catalogo.cargar();
    } on ApiException {
      // Ya quedó guardado.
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
