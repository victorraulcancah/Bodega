import 'package:flutter/material.dart';

/// "Entrar con huella": se desactiva mientras espera la huella.
class BotonHuella extends StatefulWidget {
  final Future<void> Function() enviar;

  const BotonHuella({super.key, required this.enviar});

  @override
  State<BotonHuella> createState() => _BotonHuellaState();
}

class _BotonHuellaState extends State<BotonHuella> {
  bool _enviando = false;

  Future<void> _tocar() async {
    setState(() => _enviando = true);
    try {
      await widget.enviar();
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: const Key('login-huella'),
    onPressed: _enviando ? null : _tocar,
    icon: const Icon(Icons.fingerprint),
    label: const Text('Entrar con huella'),
  );
}
