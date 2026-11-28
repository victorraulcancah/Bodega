import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/caja.dart';
import '../../domain/entities/venta.dart';
import '../components/components.dart';

/// "Cuadra", "Sobran S/ 2.00" o "Faltan S/ 1.50".
String textoDiferencia(double diferencia) {
  if (diferencia.abs() < 0.005) return 'Cuadra';
  return diferencia > 0
      ? 'Sobran ${formatMoney(diferencia)}'
      : 'Faltan ${formatMoney(-diferencia)}';
}

/// Las cuentas y los movimientos de un turno de caja.
class ResumenCaja extends StatelessWidget {
  final Caja caja;

  /// Botones que van entre las cuentas y los movimientos.
  final Widget? acciones;

  /// Anular uno anotado a mano; null: turno cerrado o sin permiso.
  final ValueChanged<MovimientoCaja>? onAnular;

  const ResumenCaja({
    super.key,
    required this.caja,
    this.acciones,
    this.onAnular,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final apagado = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final fuerte = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w800,
    );
    final efectivo = caja.cobros
        .where((c) => c.tipo == TipoPago.efectivo)
        .fold<double>(0, (suma, c) => suma + c.total);
    final otros = caja.cobros.where((c) => c.tipo != TipoPago.efectivo);
    final contado = caja.contado;
    final diferencia = caja.diferencia;
    final hora = DateFormat('dd/MM HH:mm');

    Widget fila(String etiqueta, String valor, [TextStyle? estilo]) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(etiqueta, style: estilo)),
          Text(valor, style: estilo),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Efectivo esperado', style: apagado),
              Text(
                formatMoney(caja.esperado),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                [
                  'Abierta ${hora.format(caja.abiertaEl)}',
                  ?caja.abiertaPor,
                ].join(' · '),
                style: apagado,
              ),
              const Divider(height: 24),
              fila('Apertura', formatMoney(caja.apertura)),
              fila('Cobros en efectivo', formatMoney(efectivo)),
              fila('Ingresos', formatMoney(caja.ingresos)),
              fila('Egresos', '− ${formatMoney(caja.egresos)}'),
              if (contado != null) ...[
                const Divider(height: 24),
                fila('Contado', formatMoney(contado), fuerte),
                if (diferencia != null)
                  fila(
                    'Resultado',
                    textoDiferencia(diferencia),
                    fuerte?.copyWith(
                      color: diferencia < -0.005 ? scheme.error : null,
                    ),
                  ),
                if (caja.observacion != null)
                  Text(caja.observacion!, style: apagado),
              ],
              if (otros.isNotEmpty) ...[
                const Divider(height: 24),
                Text('Fuera del cajón', style: apagado),
                for (final c in otros)
                  fila('${c.nombre} (${c.cantidad})', formatMoney(c.total)),
              ],
            ],
          ),
        ),
        if (acciones != null) ...[const SizedBox(height: 12), acciones!],
        if (caja.movimientos.isNotEmpty) ...[
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Movimientos', style: fuerte),
                for (final m in caja.movimientos)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      m.tipo == TipoCaja.ingreso
                          ? Icons.south_west
                          : Icons.north_east,
                      color: m.tipo == TipoCaja.ingreso
                          ? scheme.primary
                          : const Color(0xFFD97706),
                    ),
                    title: Text(m.motivo),
                    subtitle: Text(
                      [
                        hora.format(m.fecha),
                        ?m.usuario,
                        if (m.anulado) 'Anulado',
                      ].join(' · '),
                    ),
                    trailing: Text(
                      '${m.tipo == TipoCaja.egreso ? '− ' : ''}'
                      '${formatMoney(m.monto)}',
                      style: m.anulado
                          ? const TextStyle(
                              decoration: TextDecoration.lineThrough,
                            )
                          : null,
                    ),
                    onTap: onAnular == null || m.anulado || m.automatico
                        ? null
                        : () => onAnular!(m),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
