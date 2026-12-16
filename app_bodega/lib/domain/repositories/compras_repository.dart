import '../entities/cotizacion.dart';
import '../entities/gestion.dart';
import '../entities/lineas.dart';

abstract class ComprasRepository {
  /// Cómo quedarían el stock y el costo, sin guardar nada.
  Future<Cotizacion> cotizar(List<LineaCompra> lineas);

  /// Registra la compra: todo o nada. Repetir la misma [referencia] no la
  /// registra dos veces. Con [porRecibir] el stock no sube hasta [recibir].
  Future<void> registrar(
    List<LineaCompra> lineas, {
    required String referencia,
    int? proveedorId,
    bool credito = false,
    DateTime? vence,
    int? medioId,
    bool deCaja = false,
    bool porRecibir = false,
  });

  /// Las compras que todavía no llegan.
  Future<List<Compra>> pendientes();

  /// Ya llegó: mete lo comprado al stock.
  Future<Compra> recibir(int id);

  /// De la más reciente a la más antigua.
  Future<List<Compra>> listar(DateTime desde, DateTime hasta);

  /// Saca del stock lo comprado.
  Future<Compra> anular(int id, String motivo);
}
