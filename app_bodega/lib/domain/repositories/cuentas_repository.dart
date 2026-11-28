import '../entities/gestion.dart';

/// Cuentas por cobrar y por pagar. Cada cambio devuelve cómo quedaron.
abstract class CuentasRepository {
  Future<Cuentas> pendientes(TipoCuenta tipo);

  /// Abona desde la cuenta más antigua. [deCaja] dice si un pago en efectivo
  /// sale del cajón.
  Future<Cuentas> abonar(
    TipoCuenta tipo, {
    required int contactoId,
    required double monto,
    required int medioId,
    required String referencia,
    bool deCaja = false,
  });

  Future<Cuentas> anularAbono(int abonoId);

  /// Una deuda anotada a mano.
  Future<Cuentas> nuevaDeuda({
    required int proveedorId,
    required String concepto,
    required double monto,
    DateTime? vence,
  });

  Future<Cuentas> anularDeuda(int deudaId);
}
