import 'package:flutter/material.dart';

import '../../core/utils/format.dart';

/// El pie de una compra o una venta: el total y el botón para confirmarla. Va
/// como `bottomNavigationBar`, así los avisos flotan encima sin taparlo.
class BarraTotal extends StatelessWidget {
  final String etiqueta;
  final double total;
  final String boton;

  /// null deja el botón desactivado.
  final VoidCallback? onPressed;

  /// Por qué no se puede confirmar.
  final String? error;

  /// Se está consultando o guardando en el servidor.
  final bool ocupado;

  const BarraTotal({
    super.key,
    required this.etiqueta,
    required this.total,
    required this.boton,
    required this.onPressed,
    this.error,
    this.ocupado = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (ocupado) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 8),
            ],
            if (error != null) ...[
              Text(error!, style: TextStyle(color: theme.colorScheme.error)),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: Text(etiqueta, style: theme.textTheme.bodyMedium),
                ),
                Text(
                  formatMoney(total),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FilledButton(onPressed: onPressed, child: Text(boton)),
          ],
        ),
      ),
    );
  }
}
