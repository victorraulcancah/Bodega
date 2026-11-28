import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../domain/entities/facturacion.dart';
import '../utils/visor_pdf.dart';
import 'aviso.dart';

/// "Ticket" y "A4": piden el PDF al servidor y lo abren para imprimir o
/// compartir.
class BotonesPdf extends StatefulWidget {
  /// El número del documento, para el nombre del archivo.
  final String nombre;
  final Future<Uint8List> Function(FormatoPdf formato) pedir;

  const BotonesPdf({super.key, required this.nombre, required this.pedir});

  @override
  State<BotonesPdf> createState() => _BotonesPdfState();
}

class _BotonesPdfState extends State<BotonesPdf> {
  bool _ocupado = false;

  Future<void> _ver(FormatoPdf formato) async {
    setState(() => _ocupado = true);
    try {
      final bytes = await widget.pedir(formato);
      if (!mounted) return;
      setState(() => _ocupado = false);
      await VisorPdf.abrir(
        context,
        bytes,
        '${widget.nombre}-${formato.name}.pdf',
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _ocupado = false);
      avisar(context, e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          for (final (i, formato) in FormatoPdf.values.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _ocupado ? null : () => _ver(formato),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: Text(formato.nombre),
              ),
            ),
          ],
        ],
      ),
      if (_ocupado) const LinearProgressIndicator(),
    ],
  );
}
