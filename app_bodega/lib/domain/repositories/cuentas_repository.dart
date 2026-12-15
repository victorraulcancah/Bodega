import 'dart:typed_data';

import '../entities/gestion.dart';

/// Cuentas por cobrar y por pagar. Cada cambio devuelve cómo quedaron.
abstract class CuentasRepository {
  Future<Cuentas> pendientes(TipoCuenta tipo);

  /// Lo último que se terminó de pagar.
  Future<Cuentas> pagadas(TipoCuenta tipo);

  /// Corrige el monto o el medio de un abono. [moverCaja] dice si la diferencia
  /// de uno de otro turno entra o sale de la caja de ahora.
  Future<Cuentas> editarAbono(
    int abonoId, {
    required double monto,
    required int medioId,
    required String referencia,
    bool? deCaja,
    bool moverCaja = true,
  });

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

  /// La cuenta de un cliente con todos sus movimientos.
  Future<EstadoCuenta> estado(int clienteId);

  Future<Uint8List> estadoPdf(int clienteId);

  /// El cliente deja plata: paga lo que debe y el resto queda a su favor.
  Future<EstadoCuenta> anticipar(
    int clienteId, {
    required double monto,
    required int medioId,
    required String referencia,
  });

  Future<EstadoCuenta> devolver(
    int clienteId, {
    required double monto,
    required int medioId,
    required String referencia,
    bool deCaja = true,
  });

  /// null: sin tope.
  Future<EstadoCuenta> fijarLinea(int clienteId, double? limite);
}
