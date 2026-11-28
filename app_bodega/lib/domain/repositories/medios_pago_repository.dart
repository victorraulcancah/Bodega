import '../entities/venta.dart';

/// Las formas de pago que acepta la bodega.
abstract class MediosPagoRepository {
  /// Los activos; con [todos], también los apagados.
  Future<List<MedioPago>> listar({bool todos = false});

  Future<void> crear({
    required String nombre,
    required TipoPago tipo,
    String? detalle,
  });

  /// El tipo no se cambia.
  Future<void> actualizar(
    int id, {
    required String nombre,
    required bool activo,
    String? detalle,
  });

  /// Solo el que nunca se usó.
  Future<void> eliminar(int id);
}
