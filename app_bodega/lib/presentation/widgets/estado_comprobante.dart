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
  final bool puedeAnular;

  /// La venta cambió: se emitió o se reenvió.
  final ValueChanged<Venta> onCambio;

  const EstadoComprobante({
    super.key,
    required this.venta,
    required this.ventas,
    required this.facturacion,
    required this.puedeEmitir,
    required this.onCambio,
    this.puedeAnular = false,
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

  Future<void> _reenviar(ComprobanteVenta comprobante) => _hacer(() async {
    final Venta venta;
    if (comprobante.id == widget.venta.comprobante?.id) {
      venta = await widget.ventas.reenviar(widget.venta);
    } else {
      // La nota de crédito: se envía y se vuelve a mirar la venta.
      await widget.facturacion.enviar(comprobante.id);
      venta = await widget.ventas.detalle(widget.venta.id);
    }
    if (mounted) widget.onCambio(venta);
  });

  /// Anular otra vez solo emite la nota que SUNAT no aceptó.
  Future<void> _rehacerNota() => _hacer(() async {
    final venta = await widget.ventas.anular(
      widget.venta,
      widget.venta.anulada!.motivo,
    );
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

  /// El estado de un comprobante, su PDF y el reenvío si hace falta.
  Widget _tarjeta(BuildContext context, ComprobanteVenta comprobante) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final estado = comprobante.estado;
    final mal = estado == EstadoSunat.rechazado || estado == EstadoSunat.error;

    return AppCard(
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
            estado.nombre,
            style: theme.textTheme.titleSmall?.copyWith(
              color: mal ? scheme.error : scheme.primary,
            ),
          ),
          if (estado != EstadoSunat.aceptado)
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
          if (estado.sePuedeEnviar && widget.puedeEmitir) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _ocupado ? null : () => _reenviar(comprobante),
              icon: const Icon(Icons.send),
              label: const Text('Enviar de nuevo a SUNAT'),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final comprobante = widget.venta.comprobante;
    final estado = comprobante?.estado;
    final anulada = widget.venta.anulada != null;
    final nota = comprobante?.notaCredito;
    // Una rechazada no sirve: se puede emitir otra.
    final sinValido = estado == null || estado == EstadoSunat.rechazado;
    final faltaNota =
        anulada &&
        (estado == EstadoSunat.aceptado || estado == EstadoSunat.observado) &&
        (nota == null || nota.estado == EstadoSunat.rechazado);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (comprobante != null) _tarjeta(context, comprobante),
        if (nota != null) ...[
          const SizedBox(height: 10),
          _tarjeta(context, nota),
        ],
        if (faltaNota && widget.puedeAnular) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _ocupado ? null : _rehacerNota,
            icon: const Icon(Icons.refresh),
            label: const Text('Emitir la nota de crédito'),
          ),
        ],
        if (sinValido && !anulada && widget.puedeEmitir) ...[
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
