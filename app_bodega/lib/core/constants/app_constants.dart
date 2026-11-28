import 'package:flutter/foundation.dart';

class AppConstants {
  static const String appName = 'Bodega';

  /// Ancho a partir del cual se usa el layout de tablet.
  static const double tabletBreakpoint = 600;

  /// Se indica al compilar: `--dart-define=API_URL=https://tu-dominio.com/api`.
  static const String _apiDefinida = String.fromEnvironment('API_URL');

  /// Dirección de la API; en la pantalla de ingreso también se puede escribir.
  static String get apiUrl {
    if (_apiDefinida.isNotEmpty) return _apiDefinida;

    // El emulador de Android no conoce bodega.test: ve a la PC como 10.0.2.2.
    // Ahí responde `php artisan serve`.
    final emulable =
        kDebugMode &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android;
    return emulable ? 'http://10.0.2.2:8000/api' : 'http://bodega.test/api';
  }
}
