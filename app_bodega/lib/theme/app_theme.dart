import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Tema Material 3 de Bodega: verde esmeralda, esquemas claro y oscuro. La app
/// usa roles de color (`colorScheme`): para cambiar de marca alcanza con editar
/// las constantes de aquí.
class AppTheme {
  /// Color de la marca y de las acciones.
  static const Color primary = Color(0xFF059669);

  /// El mismo verde, más profundo, para fondos con texto blanco.
  static const Color primaryButton = Color(0xFF047857);

  /// Verdes oscuros de la cabecera y los dibujos.
  static const Color brandDark = Color(0xFF064E3B);
  static const Color brandDarkAlt = Color(0xFF065F46);

  /// Texto del destino activo de la navegación en modo oscuro.
  static const Color primaryLight = Color(0xFF34D399);

  /// Relleno de los botones y marcas "fuertes" (el botón "Acciones", las
  /// barras de las gráficas).
  static Color strongFill(Brightness brightness) =>
      brightness == Brightness.dark ? primary : primaryButton;

  static const double radius = 16;

  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isLight = brightness == Brightness.light;
    Color tono(int claro, int oscuro) => Color(isLight ? claro : oscuro);

    final scheme =
        ColorScheme.fromSeed(
          seedColor: primary,
          brightness: brightness,
        ).copyWith(
          primary: primary,
          onPrimary: Colors.white,
          primaryContainer: tono(0xFFD1FAE5, 0xFF065F46),
          onPrimaryContainer: tono(0xFF064E3B, 0xFFD1FAE5),
          secondaryContainer: tono(0xFFD1FAE5, 0xFF065F46),
          onSecondaryContainer: tono(0xFF064E3B, 0xFFD1FAE5),
          // Superficies casi neutras, con un leve tono verde.
          surface: tono(0xFFF3F7F5, 0xFF0E1512),
          onSurface: tono(0xFF10221C, 0xFFF0F7F4),
          onSurfaceVariant: tono(0xFF5B6E67, 0xFF9DB2A9),
          surfaceContainerLowest: tono(0xFFFFFFFF, 0xFF17211D),
          surfaceContainerLow: tono(0xFFF3F7F5, 0xFF17211D),
          surfaceContainer: tono(0xFFE9F0ED, 0xFF1E2A25),
          surfaceContainerHigh: tono(0xFFE0EAE5, 0xFF26342E),
          surfaceContainerHighest: tono(0xFFD3E0DA, 0xFF2F3F38),
          outline: tono(0xFF6B7F77, 0xFF6B7F77),
          outlineVariant: tono(0xFFDBE6E1, 0xFF2C3A34),
          surfaceTint: Colors.transparent,
        );

    final destacado = isLight ? primaryButton : primaryLight;

    TextStyle etiqueta(bool activa, double size) => TextStyle(
      fontSize: size,
      fontWeight: activa ? FontWeight.w700 : FontWeight.w500,
      color: activa ? destacado : scheme.onSurfaceVariant,
    );

    OutlineInputBorder border([
      Color color = Colors.transparent,
      double width = 1,
    ]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: BorderSide(color: color, width: width),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      // Transiciones entre pantallas: fundido con avance suave (Android) y
      // deslizamiento nativo (iOS).
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        centerTitle: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainer,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
        border: border(),
        enabledBorder: border(),
        focusedBorder: border(primary, 1.6),
        errorBorder: border(scheme.error),
        focusedErrorBorder: border(scheme.error, 1.6),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryButton,
          minimumSize: const Size.fromHeight(54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: primary),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        indicatorColor: primary,
        height: 70,
        elevation: 0,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 23,
            color: states.contains(WidgetState.selected)
                ? Colors.white
                : scheme.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => etiqueta(states.contains(WidgetState.selected), 11),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        indicatorColor: primary,
        selectedIconTheme: const IconThemeData(color: Colors.white),
        unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
        selectedLabelTextStyle: etiqueta(true, 12),
        unselectedLabelTextStyle: etiqueta(false, 12),
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 16),
        minVerticalPadding: 12,
      ),
    );
  }
}
