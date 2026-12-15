import 'package:flutter/material.dart';

import '../../domain/entities/sesion.dart';
import '../../domain/repositories/sesion_repository.dart';
import '../components/components.dart';

const _nombres = {
  'usuarios': 'Usuarios',
  'productos': 'Productos',
  'comprobantes_mes': 'Comprobantes SUNAT este mes',
  'consultas_mes': 'Consultas de DNI y RUC este mes',
};

/// El plan de la bodega y cuánto lleva gastado de cada tope. Si no se puede
/// pedir (sin conexión), no se muestra: no es lo importante de la pantalla.
class TarjetaPlan extends StatefulWidget {
  final SesionRepository sesion;

  const TarjetaPlan({super.key, required this.sesion});

  @override
  State<TarjetaPlan> createState() => _TarjetaPlanState();
}

class _TarjetaPlanState extends State<TarjetaPlan> {
  late final Future<PlanBodega?> _plan = widget.sesion.plan().then<PlanBodega?>(
    (plan) => plan,
    onError: (_) => null,
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<PlanBodega?>(
    future: _plan,
    builder: (context, captura) {
      final plan = captura.data;
      if (plan == null) return const SizedBox.shrink();

      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Tu plan: ${plan.nombre}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              for (final e in _nombres.entries)
                if (plan.limites[e.key] case final limite?)
                  _Uso(
                    titulo: e.value,
                    usado: plan.uso[e.key] ?? 0,
                    limite: limite,
                  ),
            ],
          ),
        ),
      );
    },
  );
}

class _Uso extends StatelessWidget {
  final String titulo;
  final int usado;
  final int limite;

  const _Uso({required this.titulo, required this.usado, required this.limite});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lleno = usado >= limite;

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(titulo)),
              Text(
                '$usado de $limite',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: lleno ? theme.colorScheme.error : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: limite == 0 ? 1 : (usado / limite).clamp(0.0, 1.0),
              minHeight: 6,
              color: lleno ? theme.colorScheme.error : null,
            ),
          ),
        ],
      ),
    );
  }
}
