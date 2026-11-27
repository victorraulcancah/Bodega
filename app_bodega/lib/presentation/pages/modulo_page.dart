import 'package:flutter/material.dart';

import '../components/components.dart';
import '../modules/app_modulo.dart';

/// Pantalla de un módulo que todavía no está construido: encabezado, estado
/// vacío y el botón "Acciones". Cuando un módulo tenga su propia pantalla, se
/// reemplaza en `MainShellPage` y esta sigue sirviendo a los demás.
class ModuloPage extends StatelessWidget {
  final AppModulo modulo;

  const ModuloPage({super.key, required this.modulo});

  void _pendiente(BuildContext context, AccionModulo accion) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('${accion.label}: próximamente')),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Column(
          children: [
            AppPageHeader(icon: modulo.iconoActivo, title: modulo.titulo),
            Expanded(
              child: AppEmptyState(
                icon: modulo.icono,
                title: modulo.titulo,
                message: 'Este módulo está en construcción.',
              ),
            ),
          ],
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: AppSpeedDial(
            actions: [
              for (final accion in modulo.acciones)
                AppSpeedDialAction(
                  label: accion.label,
                  icon: accion.icono,
                  color: accion.color,
                  onPressed: () => _pendiente(context, accion),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
