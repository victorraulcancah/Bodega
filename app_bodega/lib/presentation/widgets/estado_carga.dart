import 'package:flutter/material.dart';

import '../components/components.dart';

/// Lo que se ve mientras llegan los datos o cuando no se pudieron traer.
class EstadoCarga extends StatelessWidget {
  final bool cargando;
  final String? error;
  final VoidCallback onReintentar;

  const EstadoCarga({
    super.key,
    required this.cargando,
    required this.error,
    required this.onReintentar,
  });

  @override
  Widget build(BuildContext context) {
    if (cargando || error == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return AppEmptyState(
      icon: Icons.cloud_off_outlined,
      title: 'No se pudo cargar',
      message: error,
      action: FilledButton.icon(
        onPressed: onReintentar,
        icon: const Icon(Icons.refresh),
        label: const Text('Reintentar'),
      ),
    );
  }
}
