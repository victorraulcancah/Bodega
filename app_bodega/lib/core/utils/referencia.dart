import 'dart:math';

/// Identificador único de una venta o compra. Si la app reintenta con el mismo,
/// el servidor no la registra dos veces.
String nuevaReferencia() {
  final azar = Random.secure();
  final cola = List.generate(
    8,
    (_) => azar.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  return 'app-${DateTime.now().millisecondsSinceEpoch}-$cola';
}
