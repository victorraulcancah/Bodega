import 'package:flutter/material.dart';

import '../utils/barcode_scanner.dart';

/// Campo para un código de barras: se escribe, se lee con una pistola lectora
/// (que escribe y manda Enter) o con la cámara.
class CampoCodigo extends StatelessWidget {
  final TextEditingController control;
  final String etiqueta;

  /// Se llama con cada código leído o confirmado con Enter.
  final ValueChanged<String>? alLeer;

  final FocusNode? foco;

  /// Texto de apoyo bajo el campo.
  final String? ayuda;

  const CampoCodigo({
    super.key,
    required this.control,
    this.etiqueta = 'Código de barras',
    this.alLeer,
    this.foco,
    this.ayuda,
  });

  void _avisar(String codigo) {
    final limpio = codigo.trim();
    if (limpio.isNotEmpty) alLeer?.call(limpio);
  }

  Future<void> _escanear(BuildContext context) async {
    final codigo = await BarcodeScanner.scan(context);
    if (codigo == null || !context.mounted) return;
    control.text = codigo;
    _avisar(codigo);
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: control,
    focusNode: foco,
    autocorrect: false,
    enableSuggestions: false,
    onSubmitted: _avisar,
    decoration: InputDecoration(
      labelText: etiqueta,
      helperText: ayuda,
      helperMaxLines: 2,
      prefixIcon: const Icon(Icons.barcode_reader),
      suffixIcon: IconButton(
        tooltip: 'Escanear con la cámara',
        icon: const Icon(Icons.photo_camera_outlined),
        onPressed: () => _escanear(context),
      ),
    ),
  );
}
