import '../entities/cotizacion.dart';
import '../entities/lineas.dart';

abstract class ComprasRepository {
  /// Cómo quedarían el stock y el costo, sin guardar nada.
  Future<Cotizacion> cotizar(List<LineaCompra> lineas);

  /// Recibe la mercadería: todo o nada. Repetir la misma [referencia] no la
  /// registra dos veces.
  Future<void> registrar(
    List<LineaCompra> lineas, {
    required String referencia,
  });
}
