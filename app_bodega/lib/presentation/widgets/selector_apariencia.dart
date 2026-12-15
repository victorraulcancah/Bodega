import 'package:flutter/material.dart';

import '../state/control_apariencia.dart';

/// Deja lo elegido al alcance de cualquier pantalla.
class AparienciaScope extends InheritedNotifier<ControlApariencia> {
  const AparienciaScope({
    super.key,
    required super.notifier,
    required super.child,
  });

  static ControlApariencia? de(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AparienciaScope>()?.notifier;
}

/// La barra de abajo o el menú lateral.
class SelectorMenu extends StatelessWidget {
  const SelectorMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final control = AparienciaScope.de(context);
    if (control == null) return const SizedBox.shrink();

    return _Opciones<bool>(
      opciones: const {false: 'Menú abajo', true: 'Menú lateral'},
      valor: control.menuLateral,
      onElegir: (lateral) => control.elegirMenu(lateral: lateral),
    );
  }
}

/// Claro, oscuro o el del teléfono.
class SelectorTema extends StatelessWidget {
  const SelectorTema({super.key});

  @override
  Widget build(BuildContext context) {
    final control = AparienciaScope.de(context);
    if (control == null) return const SizedBox.shrink();

    return _Opciones<ThemeMode>(
      opciones: const {
        ThemeMode.light: 'Claro',
        ThemeMode.dark: 'Oscuro',
        ThemeMode.system: 'Sistema',
      },
      valor: control.tema,
      onElegir: control.elegirTema,
    );
  }
}

class _Opciones<T> extends StatelessWidget {
  final Map<T, String> opciones;
  final T valor;
  final ValueChanged<T> onElegir;

  const _Opciones({
    required this.opciones,
    required this.valor,
    required this.onElegir,
  });

  @override
  Widget build(BuildContext context) {
    // Van en una fila: la letra crece hasta donde entran.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.1,
      child: SizedBox(
        width: double.infinity,
        child: SegmentedButton<T>(
          showSelectedIcon: false,
          style: const ButtonStyle(
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 4),
            ),
          ),
          segments: [
            for (final o in opciones.entries)
              ButtonSegment(value: o.key, label: Text(o.value)),
          ],
          selected: {valor},
          onSelectionChanged: (elegido) => onElegir(elegido.first),
        ),
      ),
    );
  }
}
