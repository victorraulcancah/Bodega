import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/producto.dart';
import '../../domain/entities/venta.dart';
import '../../domain/logic/medidas.dart';
import '../../domain/repositories/facturacion_repository.dart';
import '../../domain/repositories/ventas_repository.dart';
import '../components/components.dart';
import '../widgets/aviso.dart';
import '../widgets/botones_pdf.dart';
import '../widgets/dialogos.dart';
import '../widgets/estado_comprobante.dart';

/// Una venta cobrada: lo que se llevó, cómo se pagó y su comprobante.
class NotaVentaPage extends StatefulWidget {
  final Venta venta;
  final VentasRepository ventas;

  /// null: el rol no ve comprobantes.
  final FacturacionRepository? facturacion;
  final bool puedeEmitir;
  final bool puedeAnular;

  /// Al venir de cobrar, permite empezar otra sin volver atrás.
  final WidgetBuilder? otraVenta;

  /// Abre el mostrador para cambiarla y devuelve cómo quedó; null: sin permiso.
  final Future<Venta?> Function(BuildContext context, Venta venta)? onEditar;

  /// Vuelve a cobrar una venta con comprobante recién anulada; null: no vende.
  final void Function(BuildContext context, Venta anulada)? onCorregir;

  const NotaVentaPage({
    super.key,
    required this.venta,
    required this.ventas,
    this.facturacion,
    this.puedeEmitir = false,
    this.puedeAnular = false,
    this.otraVenta,
    this.onEditar,
    this.onCorregir,
  });

  @override
  State<NotaVentaPage> createState() => _NotaVentaPageState();
}

class _NotaVentaPageState extends State<NotaVentaPage> {
  late Venta _venta = widget.venta;

  Future<void> _anular() async {
    final comprobante = _venta.comprobante;
    final anulada = await pedirMotivo<Venta>(
      context,
      titulo: 'Anular venta',
      explicacion: comprobante == null
          ? 'Lo vendido vuelve al stock y el dinero sale de la caja.'
          : 'Lo vendido vuelve al stock y se emite la nota de crédito de '
                '${comprobante.numero}.',
      anular: (motivo) => widget.ventas.anular(_venta, motivo),
    );
    if (anulada != null && mounted) setState(() => _venta = anulada);
  }

  Future<void> _editar() async {
    final corregida = await widget.onEditar!(context, _venta);
    if (corregida == null || !mounted) return;

    setState(() => _venta = corregida);
    avisar(context, 'Venta corregida.');
  }

  /// Una boleta o factura no se cambia: se anula y se cobra otra vez.
  Future<void> _corregir() async {
    final anulada = await pedirMotivo<Venta>(
      context,
      titulo: 'Corregir la venta',
      explicacion:
          'Se anula ${_venta.comprobante!.numero} con su nota de crédito y '
          'se abre la venta para cobrarla bien.',
      anular: (motivo) => widget.ventas.anular(_venta, motivo),
    );
    if (anulada == null || !mounted) return;

    setState(() => _venta = anulada);
    widget.onCorregir!(context, anulada);
  }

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
    final siguiente = widget.otraVenta;
    final venta = _venta;
    final comprobante = venta.comprobante;
    final facturacion = widget.facturacion;
    final anulada = venta.anulada;

    Widget fila(String etiqueta, String valor, [TextStyle? estilo]) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        // El valor va al borde y, con letra grande, baja de línea.
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(etiqueta, style: estilo)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(valor, style: estilo, textAlign: TextAlign.end),
          ),
        ],
      ),
    );

    return Scaffold(
      body: Column(
        children: [
          AppPageHeader(
            icon: comprobante == null
                ? Icons.sticky_note_2
                : Icons.receipt_long,
            title: comprobante?.tipo.nombre ?? 'Nota de venta',
            subtitle: comprobante == null
                ? venta.numero
                : '${comprobante.numero} · ${venta.numero}',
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
                      textAlign: TextAlign.center,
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
                                    if (linea.regalo)
                                      Text(
                                        'Regalo · vale '
                                        '${formatMoney(linea.descuento)}',
                                        style: apagado?.copyWith(
                                          color: theme.colorScheme.primary,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      )
                                    else if (linea.descuento > 0)
                                      Text(
                                        'Descuento −${formatMoney(linea.descuento)}',
                                        style: apagado?.copyWith(
                                          color: theme.colorScheme.primary,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                linea.regalo
                                    ? 'Gratis'
                                    : formatMoney(linea.importe ?? 0),
                              ),
                            ],
                          ),
                        ),
                      const Divider(height: 14),
                      if (venta.descuento > 0) ...[
                        fila('Sin descuentos', formatMoney(venta.subtotal)),
                        fila('Descuentos', '−${formatMoney(venta.descuento)}'),
                      ],
                      if (venta.regalos > 0)
                        fila(
                          'Regalos (lo que valen)',
                          formatMoney(venta.regalos),
                        ),
                      fila(
                        'Total',
                        formatMoney(venta.total),
                        theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      fila('Pago', venta.medio),
                      if (venta.recibido != null) ...[
                        fila('Recibido', formatMoney(venta.recibido!)),
                        fila('Vuelto', formatMoney(venta.vuelto), fuerte),
                      ],
                      if (venta.cliente != null)
                        fila('Debe', venta.cliente!, fuerte),
                      if (comprobante == null) ...[
                        const SizedBox(height: 12),
                        Text(
                          'No es un comprobante de pago.',
                          textAlign: TextAlign.center,
                          style: apagado,
                        ),
                      ],
                    ],
                  ),
                ),
                for (final cambio in venta.cambios)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Corregida el '
                      '${DateFormat('dd/MM · HH:mm').format(cambio.fecha)}'
                      '${cambio.por == null ? '' : ' por ${cambio.por}'}: '
                      'antes ${formatMoney(cambio.totalAnterior)} en '
                      '${cambio.medioAnterior}.',
                      style: apagado,
                    ),
                  ),
                if (venta.seEdita && widget.onEditar != null) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _editar,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Editar venta'),
                  ),
                ],
                // Con comprobante se imprime el comprobante.
                if (comprobante == null) ...[
                  const SizedBox(height: 12),
                  Text('Imprimir la nota de venta', style: apagado),
                  const SizedBox(height: 4),
                  BotonesPdf(
                    nombre: venta.numero,
                    pedir: (formato) => widget.ventas.pdf(venta.id, formato),
                  ),
                ],
                if (facturacion != null) ...[
                  const SizedBox(height: 12),
                  EstadoComprobante(
                    venta: venta,
                    ventas: widget.ventas,
                    facturacion: facturacion,
                    puedeEmitir: widget.puedeEmitir,
                    puedeAnular: widget.puedeAnular,
                    onCambio: (nueva) => setState(() => _venta = nueva),
                  ),
                ],
                if (widget.puedeAnular &&
                    widget.onCorregir != null &&
                    anulada == null &&
                    !venta.seEdita) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _corregir,
                    icon: const Icon(Icons.edit_note),
                    label: const Text('Corregir: anular y cobrar de nuevo'),
                  ),
                ],
                if (widget.puedeAnular && anulada == null) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _anular,
                    icon: const Icon(Icons.block),
                    label: const Text('Anular venta'),
                  ),
                ],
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
