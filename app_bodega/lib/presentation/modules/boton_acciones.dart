import 'package:flutter/material.dart';

import '../components/components.dart';
import 'app_modulo.dart';

/// El botón "Acciones" de un módulo. Va dentro de un `Stack`, abajo a la
/// derecha. Mientras una acción no esté construida, lo avisa.
class BotonAcciones extends StatelessWidget {
  final AppModulo modulo;

  /// Lo que hace cada acción ya construida, por su nombre.
  final Map<String, VoidCallback> construidas;

  /// Las que ahora no vienen al caso (cerrar una caja cerrada), por su nombre.
  final Set<String> ocultas;

  const BotonAcciones({
    super.key,
    required this.modulo,
    this.construidas = const {},
    this.ocultas = const {},
  });

  void _pendiente(BuildContext context, AccionModulo accion) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${accion.label}: próximamente'),
          // Deja libre la esquina del botón "Acciones" para seguir usándolo.
          margin: const EdgeInsets.fromLTRB(16, 0, 96, 16),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final visibles = [
      for (final accion in modulo.acciones)
        if (!ocultas.contains(accion.label)) accion,
    ];
    // Sin nada que este rol pueda hacer, no hay botón.
    if (visibles.isEmpty) return const SizedBox.shrink();

    return Positioned(
      right: 16,
      bottom: 16,
      child: AppSpeedDial(
        // Ventas tiene cinco: se ven todas sin deslizar.
        visibleCount: 5,
        actions: [
          for (final accion in visibles)
            AppSpeedDialAction(
              label: accion.label,
              icon: accion.icono,
              color: accion.color,
              onPressed:
                  construidas[accion.label] ??
                  () => _pendiente(context, accion),
            ),
        ],
      ),
    );
  }
}
