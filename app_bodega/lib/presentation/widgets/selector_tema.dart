import 'package:flutter/material.dart';

import '../state/control_tema.dart';

/// Deja el tema elegido al alcance de cualquier pantalla.
class TemaScope extends InheritedNotifier<ControlTema> {
  const TemaScope({super.key, required super.notifier, required super.child});

  static ControlTema? de(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TemaScope>()?.notifier;
}

/// Claro, oscuro o el del teléfono.
class SelectorTema extends StatelessWidget {
  const SelectorTema({super.key});

  @override
  Widget build(BuildContext context) {
    final control = TemaScope.de(context);
    if (control == null) return const SizedBox.shrink();

    // Las tres opciones van en una fila: la letra crece hasta donde entran.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.1,
      child: SegmentedButton<ThemeMode>(
        showSelectedIcon: false,
        style: const ButtonStyle(
          padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 4)),
        ),
        segments: const [
          ButtonSegment(value: ThemeMode.light, label: Text('Claro')),
          ButtonSegment(value: ThemeMode.dark, label: Text('Oscuro')),
          ButtonSegment(value: ThemeMode.system, label: Text('Sistema')),
        ],
        selected: {control.value},
        onSelectionChanged: (elegido) => control.elegir(elegido.first),
      ),
    );
  }
}
