import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../domain/entities/facturacion.dart';
import '../../domain/entities/venta.dart';
import '../../domain/repositories/facturacion_repository.dart';
import '../../domain/repositories/ventas_repository.dart';
import '../components/components.dart';
import '../utils/visor_pdf.dart';
import 'aviso.dart';
import 'comprobante_campos.dart';

/// La parte electrónica de una venta: cómo va ante SUNAT, su PDF y, si quedó
/// como nota de venta, el botón para emitirla.
class EstadoComprobante extends StatefulWidget {
  final Venta venta;
  final VentasRepository ventas;
  final FacturacionRepository facturacion;
  final bool puedeEmitir;

  /// La venta cambió: se emitió o se reenvió.
  final ValueChanged<Venta> onCambio;

  const EstadoComprobante({
    super.key,
    required this.venta,
    required this.ventas,
    required this.facturacion,
    required this.puedeEmitir,
    required this.onCambio,
  });

  @override
  State<EstadoComprobante> createState() => _EstadoComprobanteState();
}

class _EstadoComprobanteState extends State<EstadoComprobante> {
  bool _ocupado = false;

  /// Una cosa a la vez; el motivo de lo que falle se avisa abajo.
  Future<void> _hacer(Future<void> Function() tarea) async {
    setState(() => _ocupado = true);
    try {
      await tarea();
    } on ApiException catch (e) {
      if (mounted) avisar(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _verPdf(ComprobanteVenta comprobante, FormatoPdf formato) =>
      _hacer(() async {
        final bytes = await widget.facturacion.pdf(comprobante.id, formato);
        if (!mounted) return;
        setState(() => _ocupado = false);
        await VisorPdf.abrir(
          context,
          bytes,
          '${comprobante.numero}-${formato.name}.pdf',
        );
      });

  Future<void> _reenviar() => _hacer(() async {
    final venta = await widget.ventas.reenviar(widget.venta);
    if (mounted) widget.onCambio(venta);
  });

  Future<void> _emitir() => _hacer(() async {
    final situacion = await widget.facturacion.situacion();
    if (!mounted) return;
    if (!situacion.disponible) {
      avisar(context, situacion.motivo ?? 'No se puede emitir.');
      return;
    }
    setState(() => _ocupado = false);
    final venta = await pedirComprobante(
      context,
      ventas: widget.ventas,
      venta: widget.venta,
      situacion: situacion,
    );
    if (venta != null && mounted) widget.onCambio(venta);
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final comprobante = widget.venta.comprobante;
    final estado = comprobante?.estado;
    final mal = estado == EstadoSunat.rechazado || estado == EstadoSunat.error;
    // Una rechazada no sirve: se puede emitir otra.
    final sinValido = estado == null || estado == EstadoSunat.rechazado;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (comprobante != null)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${comprobante.tipo.nombre} ${comprobante.numero}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  comprobante.estado.nombre,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: mal ? scheme.error : scheme.primary,
                  ),
                ),
                if (comprobante.estado != EstadoSunat.aceptado)
                  if (comprobante.mensaje case final mensaje?)
                    Text(mensaje, style: theme.textTheme.bodySmall),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final (i, formato) in FormatoPdf.values.indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _ocupado
                              ? null
                              : () => _verPdf(comprobante, formato),
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                          label: Text(formato.nombre),
                        ),
                      ),
                    ],
                  ],
                ),
                if (comprobante.estado.sePuedeEnviar && widget.puedeEmitir) ...[
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: _ocupado ? null : _reenviar,
                    icon: const Icon(Icons.send),
                    label: const Text('Enviar de nuevo a SUNAT'),
                  ),
                ],
              ],
            ),
          ),
        if (sinValido && widget.puedeEmitir) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _ocupado ? null : _emitir,
            icon: const Icon(Icons.receipt_long),
            label: const Text('Emitir boleta o factura'),
          ),
        ],
        if (_ocupado)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: LinearProgressIndicator(),
          ),
      ],
    );
  }
}
