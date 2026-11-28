import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../domain/entities/cotizacion.dart';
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
  }) async {
    await _api.enviar('compras', {
      'referencia_externa': referencia,
      'lineas': lineas.map(lineaCompraAJson).toList(),
    });

    // La compra ya quedó: si esto falla, se ve al recargar.
    try {
      await _catalogo.refrescar(lineas.map((l) => l.producto.id));
    } on ApiException {
      return;
    }
  }
}
