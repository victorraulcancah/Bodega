import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../domain/entities/caja.dart';
import '../../domain/repositories/caja_repository.dart';
import 'mapeos.dart';

class CajaApi extends ChangeNotifier implements CajaRepository {
  CajaApi(this._api);

  final ApiClient _api;
  Caja? _actual;
  bool _conocida = false;
  bool _cargando = false;
  String? _error;
  bool _cerrado = false;

  @override
  Caja? get actual => _actual;

  @override
  bool get conocida => _conocida;

  @override
  bool get cargando => _cargando;

  @override
  String? get error => _error;

  @override
  Future<void> cargar() async {
    _cargando = true;
    _error = null;
    notifyListeners();

    try {
      final respuesta = await _api.obtener('caja');
      final datos = respuesta['data'] as Json?;
      _actual = datos == null ? null : cajaDe(datos);
      _conocida = true;
    } on ApiException catch (e) {
      _error = e.mensaje;
    } finally {
      _cargando = false;
      notifyListeners();
    }
  }

  @override
  Future<void> refrescar() => _conocida ? cargar() : Future.value();

  @override
  Future<void> abrir(double monto) =>
      _cambiar(() => _api.enviar('caja/abrir', {'monto_apertura': monto}));

  @override
  Future<void> mover(
    int cajaId,
    TipoCaja tipo,
    double monto,
    String motivo, {
    required String referencia,
  }) => _cambiar(
    () => _api.enviar('caja/movimientos', {
      'caja_id': cajaId,
      'tipo': tipo.name,
      'monto': monto,
      'motivo': motivo,
      'referencia_externa': referencia,
    }),
  );

  @override
  Future<void> anularMovimiento(int id) => _cambiar(
    () => _api.enviar('caja/movimientos/$id/anular', const <String, Object>{}),
  );

  /// Guarda cómo quedó la caja. Si falla, se vuelve a mirar: pudo cambiar
  /// desde otro teléfono.
  Future<Caja> _cambiar(Future<Json> Function() pedido) async {
    try {
      final respuesta = await pedido();
      final caja = cajaDe(respuesta['data'] as Json);
      _actual = caja.abierta ? caja : null;
      _conocida = true;
      _error = null;
      notifyListeners();
      return caja;
    } on ApiException catch (e) {
      if (!e.sinConexion) await refrescar();
      rethrow;
    }
  }

  @override
  Future<Caja> cerrar(int cajaId, double contado, {String? observacion}) =>
      _cambiar(
        () => _api.enviar('caja/cerrar', {
          'caja_id': cajaId,
          'monto_contado': contado,
          'observacion': observacion,
        }),
      );

  @override
  Future<List<CajaCerrada>> historial() async {
    final respuesta = await _api.obtener('cajas', {'por_pagina': '20'});
    return lista(respuesta['data']).map(cajaCerradaDe).toList();
  }

  @override
  Future<Caja> detalle(int id) async {
    final respuesta = await _api.obtener('cajas/$id');
    return cajaDe(respuesta['data'] as Json);
  }

  @override
  void notifyListeners() {
    // Una respuesta puede llegar después de cerrar la sesión.
    if (!_cerrado) super.notifyListeners();
  }

  @override
  void dispose() {
    _cerrado = true;
    super.dispose();
  }
}
