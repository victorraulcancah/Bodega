import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../domain/entities/facturacion.dart';
import '../../domain/entities/venta.dart';
import '../../domain/repositories/facturacion_repository.dart';
import '../../domain/repositories/ventas_repository.dart';
import 'aviso.dart';
import 'comprobante_campos.dart';
import 'tarjeta_comprobante.dart';

/// La parte electrónica de una venta: su comprobante, la nota de crédito si se
/// anuló y, si quedó como nota de venta, el botón para emitirlo.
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

  Future<void> _reenviar(ComprobanteVenta comprobante) async {
    final Venta venta;
    if (comprobante.id == widget.venta.comprobante?.id) {
      venta = await widget.ventas.reenviar(widget.venta);
    } else {
      // La nota de crédito: se envía y se vuelve a mirar la venta.
      await widget.facturacion.enviar(comprobante.id);
      venta = await widget.ventas.detalle(widget.venta.id);
    }
    if (mounted) widget.onCambio(venta);
  }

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

  Widget _tarjeta(ComprobanteVenta comprobante) => TarjetaComprobante(
    key: ValueKey(comprobante.id),
    comprobante: comprobante,
    facturacion: widget.facturacion,
    onReenviar: widget.puedeEmitir ? () => _reenviar(comprobante) : null,
  );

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
        if (comprobante != null) _tarjeta(comprobante),
        if (nota != null) ...[const SizedBox(height: 10), _tarjeta(nota)],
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
