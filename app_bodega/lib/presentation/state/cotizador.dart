import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/network/api_exception.dart';
import '../../domain/entities/cotizacion.dart';

/// Pide al servidor la cotización de lo que se está armando. Espera un instante
/// a que la persona termine de escribir y descarta las respuestas atrasadas.
class Cotizador extends ChangeNotifier {
  Cotizador({this.espera = const Duration(milliseconds: 300)});

  final Duration espera;

  Cotizacion? _resultado;
  String? _error;
  bool _calculando = false;
  Timer? _reloj;
  int _turno = 0;

  Cotizacion? get resultado => _resultado;
  String? get error => _error;
  bool get calculando => _calculando;

  /// Con [calculo] en null se limpia.
  void pedir(Future<Cotizacion> Function()? calculo) {
    final turno = _reiniciar();
    _calculando = calculo != null;
    notifyListeners();
    if (calculo == null) return;

    _reloj = Timer(espera, () async {
      Cotizacion? resultado;
      String? error;
      try {
        resultado = await calculo();
      } on ApiException catch (e) {
        error = e.mensaje;
      }
      if (turno != _turno) return;

      _resultado = resultado;
      _error = error;
      _calculando = false;
      notifyListeners();
    });
  }

  /// Lo escrito no alcanza ni para preguntar.
  void fallar(String mensaje) {
    _reiniciar();
    _error = mensaje;
    notifyListeners();
  }

  int _reiniciar() {
    _reloj?.cancel();
    _resultado = null;
    _error = null;
    _calculando = false;
    return ++_turno;
  }

  @override
  void dispose() {
    _reiniciar();
    super.dispose();
  }
}
