import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../domain/entities/facturacion.dart';
import '../../domain/repositories/facturacion_repository.dart';
import '../components/components.dart';
import 'aviso.dart';
import 'botones_pdf.dart';

/// Cómo va un comprobante ante SUNAT, su PDF y el reenvío si hace falta.
class TarjetaComprobante extends StatefulWidget {
  final ComprobanteVenta comprobante;
  final FacturacionRepository facturacion;

  /// Vuelve a enviarlo y actualiza la pantalla; null: sin permiso.
  final Future<void> Function()? onReenviar;

  const TarjetaComprobante({
    super.key,
    required this.comprobante,
    required this.facturacion,
    this.onReenviar,
  });

  @override
  State<TarjetaComprobante> createState() => _TarjetaComprobanteState();
}

class _TarjetaComprobanteState extends State<TarjetaComprobante> {
  bool _enviando = false;

  Future<void> _reenviar() async {
    setState(() => _enviando = true);
    try {
      await widget.onReenviar!();
    } on ApiException catch (e) {
      if (mounted) avisar(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final comprobante = widget.comprobante;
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
          BotonesPdf(
            nombre: comprobante.numero,
            pedir: (formato) => widget.facturacion.pdf(comprobante.id, formato),
          ),
          if (estado.sePuedeEnviar && widget.onReenviar != null) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _enviando ? null : _reenviar,
              icon: const Icon(Icons.send),
              label: const Text('Enviar de nuevo a SUNAT'),
            ),
          ],
        ],
      ),
    );
  }
}
