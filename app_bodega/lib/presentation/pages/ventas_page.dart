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
import '../widgets/datos_remotos.dart';
import '../widgets/estado_carga.dart';
import '../widgets/periodo.dart';
import 'nota_venta_page.dart';

/// Lo vendido, el botón para vender y las ventas hechas, de hoy o de días atrás.
class VentasPage extends StatefulWidget {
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

  /// Cambiar una nota de venta; null: sin permiso.
  final Future<Venta?> Function(BuildContext context, Venta venta)? onEditar;

  /// Volver a cobrar una venta con comprobante; null: no vende.
  final void Function(BuildContext context, Venta anulada)? onCorregir;

  const VentasPage({
    super.key,
    required this.modulo,
    required this.ventas,
    required this.onNuevaVenta,
    this.facturacion,
    this.puedeEmitir = false,
    this.puedeAnular = false,
    this.onEditar,
    this.onCorregir,
  });

  @override
  State<VentasPage> createState() => _VentasPageState();
}

class _VentasPageState extends State<VentasPage> {
  Periodo _periodo = Periodo.hoy;

  /// Cambia para volver a pedir las de otros días.
  int _version = 0;

  VentasRepository get _ventas => widget.ventas;

  Future<void> _ver(Venta venta) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => NotaVentaPage(
          venta: venta,
          ventas: _ventas,
          facturacion: widget.facturacion,
          puedeEmitir: widget.puedeEmitir,
          puedeAnular: widget.puedeAnular,
          onEditar: widget.onEditar,
          onCorregir: widget.onCorregir,
        ),
      ),
    );
    // Al volver pudo quedar corregida o anulada.
    if (mounted) setState(() => _version++);
  }

  Widget _lista(
    List<Venta> lista,
    ResumenVentas resumen, {
    required Future<void> Function() recargar,
    bool cargando = false,
  }) {
    final vender = widget.onNuevaVenta;

    return RefreshIndicator(
      onRefresh: recargar,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        // Abajo queda libre para que "Acciones" no tape el final.
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
        children: [
          _Resumen(periodo: _periodo, resumen: resumen),
          const SizedBox(height: 12),
          if (vender != null)
            FilledButton.icon(
              onPressed: vender,
              icon: const Icon(Icons.add_shopping_cart),
              label: const Text('Nueva venta'),
            ),
          const SizedBox(height: 12),
          if (cargando && lista.isEmpty)
            const Center(child: CircularProgressIndicator())
          else if (lista.isEmpty)
            AppEmptyState(
              icon: Icons.receipt_long,
              title: _periodo == Periodo.hoy
                  ? 'Todavía no hay ventas hoy'
                  : 'Sin ventas en este periodo',
              message: 'Las que cobres aparecerán aquí.',
            ),
          for (final venta in lista)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _TarjetaVenta(
                venta: venta,
                conDia: _periodo != Periodo.hoy,
                abrir: () => _ver(venta),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vender = widget.onNuevaVenta;

    return Stack(
      children: [
        Column(
          children: [
            AppPageHeader(
              icon: widget.modulo.iconoActivo,
              title: widget.modulo.titulo,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: ElegirPeriodo(
                  valor: _periodo,
                  onCambio: (p) => setState(() => _periodo = p),
                ),
              ),
            ),
            Expanded(
              // Hoy se actualiza solo; otros días se piden al elegirlos.
              child: _periodo == Periodo.hoy
                  ? ListenableBuilder(
                      listenable: _ventas,
                      builder: (context, _) {
                        final lista = _ventas.ventas;

                        if (lista.isEmpty && _ventas.error != null) {
                          return EstadoCarga(
                            cargando: _ventas.cargando,
                            error: _ventas.error,
                            onReintentar: _ventas.cargar,
                          );
                        }
                        return _lista(
                          lista,
                          _ventas.resumen,
                          recargar: _ventas.cargar,
                          cargando: _ventas.cargando,
                        );
                      },
                    )
                  : DatosRemotos<({List<Venta> ventas, ResumenVentas resumen})>(
                      key: ValueKey('$_periodo-$_version'),
                      cargar: () =>
                          _ventas.listar(_periodo.desde, _periodo.hasta),
                      builder: (context, datos, recargar) => _lista(
                        datos.ventas,
                        datos.resumen,
                        recargar: recargar,
                      ),
                    ),
            ),
          ],
        ),
        BotonAcciones(
          modulo: widget.modulo,
          construidas: {
            if (vender != null) ...{
              'Nueva nota de venta': vender,
              'Escanear producto': () => vender(escanear: true),
              if (widget.puedeEmitir) ...{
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
  final Periodo periodo;
  final ResumenVentas resumen;

  const _Resumen({required this.periodo, required this.resumen});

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
          Text(switch (periodo) {
            Periodo.hoy => 'Vendido hoy',
            Periodo.semana => 'Vendido en 7 días',
            Periodo.mes => 'Vendido este mes',
          }, style: apagado),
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

  /// Fuera de hoy hace falta decir de qué día es.
  final bool conDia;
  final VoidCallback abrir;

  const _TarjetaVenta({
    required this.venta,
    required this.conDia,
    required this.abrir,
  });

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
    final hora = DateFormat(conDia ? 'dd/MM HH:mm' : 'HH:mm');

    return AppPressScale(
      child: AppCard(
        onTap: abrir,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${venta.numero} · ${hora.format(venta.fecha)}'
                    '${venta.anulada != null
                        ? ' · Anulada'
                        : venta.cambios.isEmpty
                        ? ''
                        : ' · Corregida'}',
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
