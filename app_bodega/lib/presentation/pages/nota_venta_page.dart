import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/venta.dart';
import '../components/components.dart';

/// Una venta cobrada: lo que se llevó, el total y cómo se pagó.
class NotaVentaPage extends StatelessWidget {
  final Venta venta;

  /// Al venir de cobrar, permite empezar otra sin volver atrás.
  final WidgetBuilder? otraVenta;

  const NotaVentaPage({super.key, required this.venta, this.otraVenta});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final apagado = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final fuerte = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w800,
    );
    final pago = venta.pago;
    final siguiente = otraVenta;

    Widget fila(String etiqueta, String valor, [TextStyle? estilo]) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(etiqueta, style: estilo)),
          Text(valor, style: estilo),
        ],
      ),
    );

    return Scaffold(
      body: Column(
        children: [
          AppPageHeader(
            icon: Icons.sticky_note_2,
            title: 'Nota de venta',
            subtitle: venta.numero,
            trailing: IconButton(
              tooltip: 'Cerrar',
              color: Colors.white,
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        DateFormat('dd/MM/yyyy · HH:mm').format(venta.fecha),
                        style: apagado,
                      ),
                      const Divider(height: 24),
                      for (final d in venta.detalle)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(d.producto),
                                    Text(d.cantidad, style: apagado),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(formatMoney(d.importe)),
                            ],
                          ),
                        ),
                      const Divider(height: 14),
                      fila(
                        'Total',
                        formatMoney(venta.total),
                        theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      fila('Pago', pago.medio.nombre),
                      if (pago.recibido != null) ...[
                        fila('Recibido', formatMoney(pago.recibido!)),
                        fila('Vuelto', formatMoney(venta.vuelto), fuerte),
                      ],
                      if (pago.cliente != null)
                        fila('Debe', pago.cliente!, fuerte),
                      const SizedBox(height: 12),
                      Text(
                        'No es un comprobante de pago.',
                        textAlign: TextAlign.center,
                        style: apagado,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: siguiente == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  onPressed: () => Navigator.of(context)
                      .pushReplacement(MaterialPageRoute(builder: siguiente)),
                  icon: const Icon(Icons.add),
                  label: const Text('Otra venta'),
                ),
              ),
            ),
    );
  }
}
