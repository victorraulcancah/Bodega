import 'package:flutter/material.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/producto.dart';
import '../../domain/logic/medidas.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../../domain/repositories/compras_repository.dart';
import '../components/components.dart';
import '../widgets/datos_remotos.dart';
import '../widgets/operacion_sheet.dart';

/// Stock, costo, márgenes por presentación y el kardex de un producto, con los
/// botones para comprar y vender que permita el rol.
class ProductoDetallePage extends StatelessWidget {
  final CatalogoRepository catalogo;
  final int productoId;

  /// null: el rol no permite comprar.
  final ComprasRepository? compras;

  /// Empieza una venta con este producto; null: no puede vender.
  final VoidCallback? onVender;

  final bool verKardex;

  const ProductoDetallePage({
    super.key,
    required this.catalogo,
    required this.productoId,
    this.compras,
    this.onVender,
    this.verKardex = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final apagado = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final fuerte = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w800,
    );

    return Scaffold(
      body: ListenableBuilder(
        listenable: catalogo,
        builder: (context, _) {
          final p = catalogo.producto(productoId);
          // Se está cerrando la sesión.
          if (p == null) return const SizedBox.shrink();

          final simbolo = p.unidadBase.simbolo;
          final costo = p.costoPromedio;
          final comprar = compras;

          return Column(
            children: [
              AppPageHeader(
                icon: Icons.inventory_2,
                title: p.nombre,
                subtitle: [
                  p.marca,
                  p.submarca,
                  p.categoria,
                  p.subcategoria,
                ].whereType<String>().join(' · '),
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
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Stock', style: apagado),
                          Text(
                            '${textoCantidad(p.stock)} $simbolo',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(describirStock(p), style: apagado),
                          if (costo != null) ...[
                            const Divider(height: 24),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Costo promedio por $simbolo',
                                        style: apagado,
                                      ),
                                      Text(formatMoney(costo), style: fuerte),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text('Valor en almacén', style: apagado),
                                    Text(
                                      formatMoney(p.stock * costo),
                                      style: fuerte,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (comprar != null)
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(52),
                              ),
                              onPressed: () => abrirCompra(
                                context,
                                compras: comprar,
                                producto: p,
                              ),
                              icon: const Icon(Icons.add_shopping_cart),
                              label: const Text('Comprar'),
                            ),
                          ),
                        if (comprar != null && onVender != null)
                          const SizedBox(width: 12),
                        if (onVender != null)
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: onVender,
                              icon: const Icon(Icons.point_of_sale),
                              label: const Text('Vender'),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Presentaciones', style: fuerte),
                          for (final pr in p.presentaciones)
                            _FilaPresentacion(producto: p, presentacion: pr),
                        ],
                      ),
                    ),
                    if (verKardex) ...[
                      const SizedBox(height: 12),
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Kardex', style: fuerte),
                            DatosRemotos<List<Movimiento>>(
                              // Si el stock cambió, hay movimientos nuevos.
                              key: ValueKey(p.stock),
                              cargar: () => catalogo.movimientos(productoId),
                              builder: (context, movimientos, _) => Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (movimientos.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: Text(
                                        'Sin movimientos todavía.',
                                        style: apagado,
                                      ),
                                    ),
                                  for (final m in movimientos)
                                    _FilaMovimiento(
                                      movimiento: m,
                                      unidad: p.unidadBase,
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FilaPresentacion extends StatelessWidget {
  final Producto producto;
  final Presentacion presentacion;

  const _FilaPresentacion({required this.producto, required this.presentacion});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final p = presentacion;
    final margen = p.seVende ? margenDe(producto, p) : null;
    final costo = costoDe(producto, p);

    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(p.nombre),
      subtitle: Text(
        [
          '= ${textoCantidad(p.factor)} ${producto.unidadBase.simbolo}',
          if (costo != null && costo > 0) 'cuesta ${formatMoney(costo)}',
          if (p.seCompra) 'se compra',
          if (p.codigoBarras != null) 'cód. ${p.codigoBarras}',
        ].join(' · '),
      ),
      trailing: !p.seVende
          ? null
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatMoney(p.precioVenta),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (margen != null)
                  Text(
                    '${margen >= 0 ? '+' : ''}${(margen * 100).round()} %',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: margen >= 0 ? scheme.primary : scheme.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
    );
  }
}

class _FilaMovimiento extends StatelessWidget {
  final Movimiento movimiento;
  final UnidadBase unidad;

  const _FilaMovimiento({required this.movimiento, required this.unidad});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final m = movimiento;
    final compra = m.tipo == TipoMovimiento.compra;
    final importe = m.importe;

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        compra ? Icons.south_west : Icons.north_east,
        color: compra ? scheme.primary : const Color(0xFFD97706),
      ),
      title: Text(
        '${compra ? 'Compra' : 'Venta'}: '
        '${m.suelto ? describirMedida(unidad, m.unidadesBase) : '${textoCantidad(m.cantidad)} × ${m.presentacion}'}',
      ),
      subtitle: Text(
        [
          '${compra ? '+' : '−'}${textoCantidad(m.unidadesBase)} ${unidad.simbolo}',
          'queda ${textoCantidad(m.stockResultante)} ${unidad.simbolo}',
          if (m.ganancia != null) 'ganó ${formatMoney(m.ganancia!)}',
        ].join(' · '),
      ),
      trailing: importe == null ? null : Text(formatMoney(importe)),
    );
  }
}
