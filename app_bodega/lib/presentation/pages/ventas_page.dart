import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/venta.dart';
import '../../domain/logic/venta.dart';
import '../../domain/repositories/ventas_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';
import 'nota_venta_page.dart';

/// Lo vendido hoy, el botón para vender y las ventas hechas.
class VentasPage extends StatelessWidget {
  final AppModulo modulo;
  final VentasRepository ventas;

  /// Abre el mostrador; con [escanear], abre además la cámara.
  final void Function({bool escanear}) onNuevaVenta;

  const VentasPage({
    super.key,
    required this.modulo,
    required this.ventas,
    required this.onNuevaVenta,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Column(
          children: [
            AppPageHeader(
              icon: modulo.iconoActivo,
              title: modulo.titulo,
              subtitle: 'Demostración: se reinicia al cerrar la app',
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: ventas,
                builder: (context, _) {
                  final todas = ventas.ventas;
                  final hoy = ventasDelDia(todas, DateTime.now());

                  return ListView(
                    // Abajo queda libre para que "Acciones" no tape el final.
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
                    children: [
                      _Resumen(hoy: hoy),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: onNuevaVenta,
                        icon: const Icon(Icons.add_shopping_cart),
                        label: const Text('Nueva venta'),
                      ),
                      const SizedBox(height: 12),
                      if (todas.isEmpty)
                        const AppEmptyState(
                          icon: Icons.receipt_long,
                          title: 'Todavía no hay ventas',
                          message: 'Las que cobres aparecerán aquí.',
                        ),
                      for (final venta in todas)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _TarjetaVenta(venta: venta),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
        BotonAcciones(
          modulo: modulo,
          construidas: {
            'Nueva nota de venta': onNuevaVenta,
            'Escanear producto': () => onNuevaVenta(escanear: true),
          },
        ),
      ],
    );
  }
}

class _Resumen extends StatelessWidget {
  final List<Venta> hoy;

  const _Resumen({required this.hoy});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final apagado = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final total = hoy.fold<double>(0, (suma, v) => suma + v.total);
    final ganancia = hoy.fold<double>(0, (suma, v) => suma + v.ganancia);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Vendido hoy', style: apagado),
          Text(
            formatMoney(total),
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            '${hoy.length} ${hoy.length == 1 ? 'venta' : 'ventas'} · '
            'ganancia ${formatMoney(ganancia)}',
            style: apagado,
          ),
        ],
      ),
    );
  }
}

class _TarjetaVenta extends StatelessWidget {
  final Venta venta;

  const _TarjetaVenta({required this.venta});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final apagado = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final primero = venta.detalle.first.producto;
    final otros = venta.detalle.length - 1;
    final cliente = venta.pago.cliente;

    return AppPressScale(
      child: AppCard(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => NotaVentaPage(venta: venta)),
        ),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${venta.numero} · ${DateFormat('HH:mm').format(venta.fecha)}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    otros == 0 ? primero : '$primero y $otros más',
                    style: apagado,
                  ),
                  Text(
                    cliente == null
                        ? venta.pago.medio.nombre
                        : 'Fiado · $cliente',
                    style: apagado,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              formatMoney(venta.total),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
