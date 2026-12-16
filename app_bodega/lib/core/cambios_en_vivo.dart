import 'package:flutter/foundation.dart';

/// Avisa a las pantallas abiertas que algo cambió en la bodega (desde otro
/// teléfono, por ejemplo), para que vuelvan a pedir lo que muestran.
class CambiosEnVivo extends ChangeNotifier {
  void avisar() => notifyListeners();
}

final cambiosEnVivo = CambiosEnVivo();
