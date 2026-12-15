import 'package:flutter/material.dart';

import '../../core/storage/almacen.dart';

/// Claro, oscuro o como esté el teléfono. Se recuerda al cerrar la app.
class ControlTema extends ValueNotifier<ThemeMode> {
  ControlTema([this._almacen]) : super(ThemeMode.system);

  final Almacen? _almacen;
  static const _clave = 'tema';

  Future<void> restaurar() async {
    final guardado = await _almacen?.leer(_clave);
    value =
        ThemeMode.values.where((m) => m.name == guardado).firstOrNull ??
        ThemeMode.system;
  }

  void elegir(ThemeMode modo) {
    value = modo;
    _almacen?.guardar(_clave, modo.name);
  }
}
