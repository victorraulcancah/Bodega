import 'venta.dart';

/// Dinero que entra o sale de la caja sin ser una venta. Los nombres coinciden
/// con los de la API.
enum TipoCaja {
  ingreso('Ingreso'),
  egreso('Egreso');

  const TipoCaja(this.nombre);

  final String nombre;
}

/// Lo cobrado en un turno con un medio de pago.
class CobroCaja {
  final String nombre;
  final TipoPago tipo;
  final double total;
  final int cantidad;

  const CobroCaja({
    required this.nombre,
    required this.tipo,
    required this.total,
    required this.cantidad,
  });
}

class MovimientoCaja {
  final int id;

  /// Lo anotó el sistema (un cobro, una devolución): no se anula a mano.
  final bool automatico;
  final bool anulado;
  final TipoCaja tipo;
  final double monto;
  final String motivo;
  final DateTime fecha;
  final String? usuario;

  const MovimientoCaja({
    required this.id,
    this.automatico = false,
    this.anulado = false,
    required this.tipo,
    required this.monto,
    required this.motivo,
    required this.fecha,
    this.usuario,
  });
}

/// Un turno de caja con sus cuentas, tal como las calcula el servidor.
class Caja {
  final int id;
  final bool abierta;
  final DateTime abiertaEl;
  final String? abiertaPor;
  final DateTime? cerradaEl;
  final String? cerradaPor;
  final double apertura;
  final List<CobroCaja> cobros;
  final double ingresos;
  final double egresos;

  /// El efectivo que debería haber en el cajón.
  final double esperado;

  /// Solo al cerrar.
  final double? contado;

  /// Positiva sobra, negativa falta.
  final double? diferencia;
  final String? observacion;
  final List<MovimientoCaja> movimientos;

  const Caja({
    required this.id,
    required this.abierta,
    required this.abiertaEl,
    required this.apertura,
    required this.esperado,
    this.abiertaPor,
    this.cerradaEl,
    this.cerradaPor,
    this.cobros = const [],
    this.ingresos = 0,
    this.egresos = 0,
    this.contado,
    this.diferencia,
    this.observacion,
    this.movimientos = const [],
  });
}

/// Un turno cerrado, como se ve en el historial.
class CajaCerrada {
  final int id;
  final DateTime abiertaEl;
  final DateTime cerradaEl;
  final String? cerradaPor;
  final double esperado;
  final double contado;
  final double diferencia;

  const CajaCerrada({
    required this.id,
    required this.abiertaEl,
    required this.cerradaEl,
    required this.esperado,
    required this.contado,
    required this.diferencia,
    this.cerradaPor,
  });
}
