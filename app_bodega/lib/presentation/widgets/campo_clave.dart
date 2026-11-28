import 'package:flutter/material.dart';

/// Campo de contraseña con botón para verla mientras se escribe.
class CampoClave extends StatefulWidget {
  final TextEditingController control;
  final String etiqueta;
  final ValueChanged<String>? onSubmitted;
  final Iterable<String>? autofill;

  const CampoClave({
    super.key,
    required this.control,
    this.etiqueta = 'Contraseña',
    this.onSubmitted,
    this.autofill,
  });

  @override
  State<CampoClave> createState() => _CampoClaveState();
}

class _CampoClaveState extends State<CampoClave> {
  bool _oculta = true;

  @override
  Widget build(BuildContext context) => TextField(
    controller: widget.control,
    obscureText: _oculta,
    autocorrect: false,
    enableSuggestions: false,
    autofillHints: widget.autofill,
    onSubmitted: widget.onSubmitted,
    decoration: InputDecoration(
      labelText: widget.etiqueta,
      prefixIcon: const Icon(Icons.lock_outline),
      suffixIcon: IconButton(
        tooltip: _oculta ? 'Ver contraseña' : 'Ocultar contraseña',
        icon: Icon(_oculta ? Icons.visibility : Icons.visibility_off),
        onPressed: () => setState(() => _oculta = !_oculta),
      ),
    ),
  );
}
