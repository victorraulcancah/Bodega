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
    List<({int medioId, double monto})> pagos = const [],
    bool deCaja = false,
    bool porRecibir = false,
  });

  /// Las compras que todavía no llegan.
  Future<List<Compra>> pendientes();

  /// Mete al stock lo que llegó: [cantidades] por línea (su índice).
  Future<Compra> recibir(
    int id, {
    required String referencia,
    required Map<int, double> cantidades,
  });

  /// El proveedor no va a traer el resto.
  Future<Compra> finalizar(int id, String motivo);

  /// Le devuelve al proveedor parte de lo que llegó: [cantidades] por línea.
  Future<Compra> devolver(
    int id, {
    required String referencia,
    required String motivo,
    required Map<int, double> cantidades,
  });

  /// El proveedor entregó la plata que debía por esta compra.
  Future<Compra> reembolso(int id, {required int medioId, bool aCaja = false});

  /// De la más reciente a la más antigua.
  Future<List<Compra>> listar(DateTime desde, DateTime hasta, {int pagina = 1});

  /// Saca del stock lo comprado.
  Future<Compra> anular(int id, String motivo);
}
