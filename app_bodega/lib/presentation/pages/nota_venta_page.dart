import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/producto.dart';
import '../../domain/entities/venta.dart';
import '../../domain/logic/medidas.dart';
import '../components/components.dart';

/// Una venta cobrada: lo que se llevó, el total y cómo se pagó.
class NotaVentaPage extends StatelessWidget {
  final Venta venta;

  /// Al venir de cobrar, permite empezar otra sin volver atrás.
  final WidgetBuilder? otraVenta;

  const NotaVentaPage({super.key, required this.venta, this.otraVenta});

  /// "250 g" o "2 × Fardo x 10".
  String _cantidad(Movimiento linea) {
    final unidad = linea.unidad;
    return linea.suelto && unidad != null
        ? describirMedida(unidad, linea.unidadesBase)
        : '${textoCantidad(linea.cantidad)} × ${linea.presentacion}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final apagado = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final fuerte = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w800,
    );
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
                      for (final linea in venta.lineas)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(linea.producto),
                                    Text(_cantidad(linea), style: apagado),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(formatMoney(linea.importe ?? 0)),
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
                      fila('Pago', venta.medio.nombre),
                      if (venta.recibido != null) ...[
                        fila('Recibido', formatMoney(venta.recibido!)),
                        fila('Vuelto', formatMoney(venta.vuelto), fuerte),
                      ],
                      if (venta.cliente != null)
                        fila('Debe', venta.cliente!, fuerte),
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
