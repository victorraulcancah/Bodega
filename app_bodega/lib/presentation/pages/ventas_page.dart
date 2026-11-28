import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/facturacion.dart';
import '../../domain/entities/venta.dart';
import '../../domain/repositories/facturacion_repository.dart';
import '../../domain/repositories/ventas_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';
import '../widgets/estado_carga.dart';
import 'nota_venta_page.dart';

/// Lo vendido hoy, el botón para vender y las ventas hechas.
class VentasPage extends StatelessWidget {
  final AppModulo modulo;
  final VentasRepository ventas;

  /// Abre el mostrador; con [escanear], abre además la cámara. null: el rol no
  /// permite vender.
  final void Function({bool escanear, TipoComprobante? comprobante})?
  onNuevaVenta;

  /// null: el rol no ve comprobantes.
  final FacturacionRepository? facturacion;
  final bool puedeEmitir;
  final bool puedeAnular;

  const VentasPage({
    super.key,
    required this.modulo,
    required this.ventas,
    required this.onNuevaVenta,
    this.facturacion,
    this.puedeEmitir = false,
    this.puedeAnular = false,
  });

  @override
  Widget build(BuildContext context) {
    final vender = onNuevaVenta;

    return Stack(
      children: [
        Column(
          children: [
            AppPageHeader(icon: modulo.iconoActivo, title: modulo.titulo),
            Expanded(
              child: ListenableBuilder(
                listenable: ventas,
                builder: (context, _) {
                  final lista = ventas.ventas;

                  if (lista.isEmpty && ventas.error != null) {
                    return EstadoCarga(
                      cargando: ventas.cargando,
                      error: ventas.error,
                      onReintentar: ventas.cargar,
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: ventas.cargar,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      // Abajo queda libre para que "Acciones" no tape el final.
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
                      children: [
                        _Resumen(resumen: ventas.resumen),
                        const SizedBox(height: 12),
                        if (vender != null)
                          FilledButton.icon(
                            onPressed: vender,
                            icon: const Icon(Icons.add_shopping_cart),
                            label: const Text('Nueva venta'),
                          ),
                        const SizedBox(height: 12),
                        if (ventas.cargando && lista.isEmpty)
                          const Center(child: CircularProgressIndicator())
                        else if (lista.isEmpty)
                          const AppEmptyState(
                            icon: Icons.receipt_long,
                            title: 'Todavía no hay ventas hoy',
                            message: 'Las que cobres aparecerán aquí.',
                          ),
                        for (final venta in lista)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _TarjetaVenta(
                              venta: venta,
                              abrir: (_) => NotaVentaPage(
                                venta: venta,
                                ventas: ventas,
                                facturacion: facturacion,
                                puedeEmitir: puedeEmitir,
                                puedeAnular: puedeAnular,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        BotonAcciones(
          modulo: modulo,
          construidas: {
            if (vender != null) ...{
              'Nueva nota de venta': vender,
              'Escanear producto': () => vender(escanear: true),
              if (puedeEmitir) ...{
                'Nueva boleta': () =>
                    vender(comprobante: TipoComprobante.boleta),
                'Nueva factura': () =>
                    vender(comprobante: TipoComprobante.factura),
              },
            },
          },
        ),
      ],
    );
  }
}

class _Resumen extends StatelessWidget {
  final ResumenVentas resumen;

  const _Resumen({required this.resumen});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final apagado = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final ganancia = resumen.ganancia;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Vendido hoy', style: apagado),
          Text(
            formatMoney(resumen.total),
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            [
              '${resumen.cantidad} '
                  '${resumen.cantidad == 1 ? 'venta' : 'ventas'}',
              if (ganancia != null) 'ganancia ${formatMoney(ganancia)}',
            ].join(' · '),
            style: apagado,
          ),
        ],
      ),
    );
  }
}

class _TarjetaVenta extends StatelessWidget {
  final Venta venta;
  final WidgetBuilder abrir;

  const _TarjetaVenta({required this.venta, required this.abrir});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final apagado = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final primero = venta.lineas.firstOrNull?.producto ?? 'Venta';
    final otros = venta.lineas.length - 1;
    final cliente = venta.cliente;
    final comprobante = venta.comprobante;

    return AppPressScale(
      child: AppCard(
        onTap: () =>
            Navigator.of(context).push(MaterialPageRoute<void>(builder: abrir)),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${venta.numero} · '
                    '${DateFormat('HH:mm').format(venta.fecha)}'
                    '${venta.anulada == null ? '' : ' · Anulada'}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    otros <= 0 ? primero : '$primero y $otros más',
                    style: apagado,
                  ),
                  Text(
                    cliente == null ? venta.medio : '${venta.medio} · $cliente',
                    style: apagado,
                  ),
                  if (comprobante != null)
                    Text(
                      '${comprobante.tipo.nombre} ${comprobante.numero}'
                      '${comprobante.estado.sePuedeEnviar || comprobante.estado == EstadoSunat.rechazado ? ' · ${comprobante.estado.nombre}' : ''}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: comprobante.estado == EstadoSunat.aceptado
                            ? theme.colorScheme.primary
                            : theme.colorScheme.error,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              formatMoney(venta.total),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                decoration: venta.anulada == null
                    ? null
                    : TextDecoration.lineThrough,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
