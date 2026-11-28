import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/producto.dart';
import '../../domain/logic/medidas.dart';

/// Una línea del kardex: qué pasó, cuánto cambió el stock y cómo quedó.
class FilaMovimiento extends StatelessWidget {
  final Movimiento movimiento;

  /// Si no viene en el movimiento.
  final UnidadBase? unidad;

  /// En el kardex general hace falta decir de qué producto es.
  final bool conProducto;

  const FilaMovimiento({
    super.key,
    required this.movimiento,
    this.unidad,
    this.conProducto = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final m = movimiento;
    final medida = unidad ?? m.unidad ?? UnidadBase.unidad;
    final entra = m.cambio >= 0;
    final importe = m.importe;
    final cantidad = m.tipo == TipoMovimiento.ajuste
        ? ''
        : m.suelto
        ? ': ${describirMedida(medida, m.unidadesBase)}'
        : ': ${textoCantidad(m.cantidad)} × ${m.presentacion}';

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        m.tipo == TipoMovimiento.ajuste
            ? Icons.tune
            : entra
            ? Icons.south_west
            : Icons.north_east,
        color: entra ? scheme.primary : const Color(0xFFD97706),
      ),
      title: Text(conProducto ? m.producto : '${m.tipo.nombre}$cantidad'),
      subtitle: Text(
        [
          if (conProducto) '${m.tipo.nombre}$cantidad',
          '${entra ? '+' : '−'}${textoCantidad(m.cambio.abs())} '
              '${medida.simbolo}',
          'queda ${textoCantidad(m.stockResultante)} ${medida.simbolo}',
          if (m.ganancia != null) 'ganó ${formatMoney(m.ganancia!)}',
          ?m.motivo,
          if (conProducto) DateFormat('dd/MM HH:mm').format(m.fecha),
        ].join(' · '),
      ),
      trailing: importe == null ? null : Text(formatMoney(importe)),
    );
  }
}
