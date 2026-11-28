import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';

/// El botón de un formulario que habla con el servidor: se desactiva mientras
/// envía y muestra arriba el motivo si no se pudo.
class BotonEnviar extends StatefulWidget {
  final String texto;

  /// null deja el botón desactivado.
  final Future<void> Function()? enviar;

  const BotonEnviar({super.key, required this.texto, required this.enviar});

  @override
  State<BotonEnviar> createState() => _BotonEnviarState();
}

class _BotonEnviarState extends State<BotonEnviar> {
  bool _enviando = false;
  String? _error;

  Future<void> _tocar() async {
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      await widget.enviar!();
    } on ApiException catch (e) {
      _error = e.mensaje;
    } finally {
      // El formulario pudo cerrarse al terminar.
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_error != null) ...[
        Text(
          _error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        const SizedBox(height: 8),
      ],
      FilledButton(
        onPressed: _enviando || widget.enviar == null ? null : _tocar,
        child: _enviando
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            : Text(widget.texto),
      ),
    ],
  );
}
