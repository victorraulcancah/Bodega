import 'package:flutter/foundation.dart';

import '../entities/caja.dart';

/// La caja de la bodega. Las operaciones lanzan [ApiException] si no se pueden
/// hacer.
abstract class CajaRepository implements Listenable {
  /// El turno abierto; null si está cerrada o todavía no se sabe.
  Caja? get actual;

  /// Ya se preguntó al servidor cómo está.
  bool get conocida;

  bool get cargando;
  String? get error;

  Future<void> cargar();

  /// Si ya se había consultado, vuelve a pedirla (tras vender).
  Future<void> refrescar();

  Future<void> abrir(double monto);

  Future<void> mover(
    int cajaId,
    TipoCaja tipo,
    double monto,
    String motivo, {
    required String referencia,
  });

  /// Anula un ingreso o egreso del turno abierto.
  Future<void> anularMovimiento(int id);

  /// Cierra con el efectivo contado y devuelve el turno con su diferencia.
  Future<Caja> cerrar(int cajaId, double contado, {String? observacion});

  /// Los turnos cerrados, del más reciente al más antiguo.
  Future<List<CajaCerrada>> historial();

  Future<Caja> detalle(int id);
}
