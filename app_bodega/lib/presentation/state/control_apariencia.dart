import 'package:flutter/material.dart';

import '../../core/storage/almacen.dart';

/// Cómo quiere ver la app quien usa este teléfono: el tema y dónde va el menú.
/// Se recuerda al cerrar la app.
class ControlApariencia extends ChangeNotifier {
  ControlApariencia([this._almacen]);

  final Almacen? _almacen;
  static const _claveTema = 'tema';
  static const _claveMenu = 'menu';

  /// Claro, oscuro o como esté el teléfono.
  ThemeMode get tema => _tema;
  ThemeMode _tema = ThemeMode.system;

  /// true: menú a la izquierda; false: la barra de abajo.
  bool get menuLateral => _menuLateral;
  bool _menuLateral = false;

  Future<void> restaurar() async {
    final tema = await _almacen?.leer(_claveTema);
    _tema =
        ThemeMode.values.where((m) => m.name == tema).firstOrNull ??
        ThemeMode.system;
    _menuLateral = await _almacen?.leer(_claveMenu) == 'lateral';
    notifyListeners();
  }

  void elegirTema(ThemeMode tema) {
    _tema = tema;
    notifyListeners();
    _almacen?.guardar(_claveTema, tema.name);
  }

  void elegirMenu({required bool lateral}) {
    _menuLateral = lateral;
    notifyListeners();
    _almacen?.guardar(_claveMenu, lateral ? 'lateral' : 'abajo');
  }
}
