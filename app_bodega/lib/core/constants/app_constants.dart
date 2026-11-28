class AppConstants {
  static const String appName = 'Bodega';

  /// Ancho a partir del cual se usa el layout de tablet.
  static const double tabletBreakpoint = 600;

  /// Dirección de la API. Al compilar se cambia con
  /// `--dart-define=API_URL=https://tu-dominio.com/api`; en la pantalla de
  /// ingreso también se puede escribir.
  static const String apiUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://bodega.test/api',
  );
}
