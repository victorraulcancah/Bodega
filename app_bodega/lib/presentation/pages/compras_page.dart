import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/repositories/compras_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';
import '../widgets/datos_remotos.dart';
import '../widgets/dialogos.dart';
import '../widgets/fila_movimiento.dart';
import '../widgets/periodo.dart';

final _fecha = DateFormat('dd/MM/yyyy · HH:mm');

/// Las compras hechas, con su detalle y su anulación.
class ComprasPage extends StatefulWidget {
  final AppModulo modulo;
  final ComprasRepository compras;
  final bool puedeAnular;

  /// Abre la recepción de mercadería; null: no puede comprar.
  final void Function({bool escanear})? onRecibir;

  /// null: no puede crear proveedores.
  final VoidCallback? onNuevoProveedor;

  const ComprasPage({
    super.key,
    required this.modulo,
    required this.compras,
    required this.puedeAnular,
    this.onRecibir,
    this.onNuevoProveedor,
  });

  @override
  State<ComprasPage> createState() => _ComprasPageState();
}

class _ComprasPageState extends State<ComprasPage> {
  Periodo _periodo = Periodo.semana;

  /// Cambia para volver a pedir la lista.
  int _version = 0;

  Future<void> _ver(Compra compra) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CompraDetallePage(
          compra: compra,
          compras: widget.compras,
          puedeAnular: widget.puedeAnular,
        ),
      ),
    );
    // Al volver pudo quedar anulada.
    if (mounted) setState(() => _version++);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final recibir = widget.onRecibir;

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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (recibir != null)
                    FilledButton.icon(
                      onPressed: recibir,
                      icon: const Icon(Icons.add_shopping_cart),
                      label: const Text('Registrar compra'),
                    ),
                  const SizedBox(height: 8),
                  ElegirPeriodo(
                    valor: _periodo,
                    onCambio: (p) => setState(() => _periodo = p),
                  ),
                ],
              ),
            ),
            Expanded(
              child: DatosRemotos<List<Compra>>(
                key: ValueKey('$_periodo-$_version'),
                cargar: () =>
                    widget.compras.listar(_periodo.desde, _periodo.hasta),
                builder: (context, compras, recargar) {
                  // Lo anulado se ve, pero no se suma.
                  final total = compras
                      .where((c) => c.anulada == null)
                      .fold<double>(0, (s, c) => s + c.total);

                  return RefreshIndicator(
                    onRefresh: recargar,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
                      children: [
                        if (compras.isEmpty)
                          const AppEmptyState(
                            icon: Icons.shopping_cart_outlined,
                            title: 'Sin compras',
                            message: 'No hay compras en este periodo.',
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text('Comprado: ${formatMoney(total)}'),
                          ),
                        for (final c in compras)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: AppCard(
                              onTap: () => _ver(c),
                              padding: EdgeInsets.zero,
                              child: ListTile(
                                title: Text(c.proveedor ?? 'Sin proveedor'),
                                subtitle: Text(
                                  [
                                    _fecha.format(c.fecha),
                                    '${c.lineas.length} '
                                        '${c.lineas.length == 1 ? 'producto' : 'productos'}',
                                    if (c.anulada != null) 'Anulada',
                                    if (c.deuda != null && c.anulada == null)
                                      'al crédito',
                                  ].join(' · '),
                                  style: c.anulada == null
                                      ? null
                                      : TextStyle(
                                          color: theme.colorScheme.error,
                                        ),
                                ),
                                trailing: Text(
                                  formatMoney(c.total),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    decoration: c.anulada == null
                                        ? null
                                        : TextDecoration.lineThrough,
                                  ),
                                ),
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
          modulo: widget.modulo,
          construidas: {
            if (recibir != null) ...{
              'Registrar compra': recibir,
              'Escanear producto': () => recibir(escanear: true),
            },
            'Nuevo proveedor': ?widget.onNuevoProveedor,
          },
        ),
      ],
    );
  }
}

/// Lo que llegó en una compra y, si se puede, su anulación.
class CompraDetallePage extends StatefulWidget {
  final Compra compra;
  final ComprasRepository compras;
  final bool puedeAnular;

  const CompraDetallePage({
    super.key,
    required this.compra,
    required this.compras,
    required this.puedeAnular,
  });

  @override
  State<CompraDetallePage> createState() => _CompraDetallePageState();
}

class _CompraDetallePageState extends State<CompraDetallePage> {
  late Compra _compra = widget.compra;

  Future<void> _anular() async {
    final anulada = await pedirMotivo<Compra>(
      context,
      titulo: 'Anular compra',
      explicacion:
          'Lo comprado sale del stock y, si fue al crédito, se borra la deuda.',
      sugerencias: const ['Error al registrar', 'Se devolvió al proveedor'],
      anular: (motivo) => widget.compras.anular(_compra.id, motivo),
    );
    if (anulada != null && mounted) setState(() => _compra = anulada);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = _compra;
    final anulada = c.anulada;
    final deuda = c.deuda;

    return Scaffold(
      body: Column(
        children: [
          AppPageHeader(
            icon: Icons.shopping_cart,
            title: 'Compra',
            subtitle: _fecha.format(c.fecha),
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
                if (anulada != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'ANULADA · ${anulada.motivo}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(c.proveedor ?? 'Sin proveedor'),
                      if (deuda != null && anulada == null)
                        Text(
                          'Al crédito: faltan ${formatMoney(deuda.saldo)}'
                          '${deuda.vence == null ? '' : ' · vence ${DateFormat('dd/MM/yyyy').format(deuda.vence!)}'}',
                        ),
                      const Divider(height: 24),
                      for (final linea in c.lineas)
                        FilaMovimiento(movimiento: linea, conProducto: true),
                      const Divider(height: 24),
                      Text(
                        'Total ${formatMoney(c.total)}',
                        textAlign: TextAlign.right,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.puedeAnular && anulada == null) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _anular,
                    icon: const Icon(Icons.block),
                    label: const Text('Anular compra'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
