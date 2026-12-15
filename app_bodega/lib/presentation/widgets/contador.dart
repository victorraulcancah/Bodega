import 'package:flutter/material.dart';

import '../../domain/logic/medidas.dart';
import 'numeros.dart';

/// Cuántos van: botones − y + con la cantidad también escribible. Mientras el
/// campo esté vacío o mal escrito avisa 0.
class Contador extends StatefulWidget {
  final double valor;
  final ValueChanged<double> onCambio;

  /// Para encontrar el campo en las pruebas.
  final Key? claveCampo;

  const Contador({
    super.key,
    required this.valor,
    required this.onCambio,
    this.claveCampo,
  });

  @override
  State<Contador> createState() => _ContadorState();
}

class _ContadorState extends State<Contador> {
  late final _texto = TextEditingController(text: textoCantidad(widget.valor));

  @override
  void didUpdateWidget(Contador anterior) {
    super.didUpdateWidget(anterior);
    // El valor también cambia con los botones o al leer otra vez un código.
    if ((leerNumero(_texto.text) ?? 0) != widget.valor) {
      _texto.text = textoCantidad(widget.valor);
    }
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valor = widget.valor;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          tooltip: 'Uno menos',
          onPressed: valor > 1 ? () => widget.onCambio(valor - 1) : null,
          icon: const Icon(Icons.remove),
        ),
        SizedBox(
          width: 68,
          child: TextField(
            key: widget.claveCampo,
            controller: _texto,
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: soloDecimal,
            decoration: const InputDecoration(
              contentPadding: EdgeInsets.symmetric(vertical: 12),
            ),
            onChanged: (texto) => widget.onCambio(leerNumero(texto) ?? 0),
          ),
        ),
        IconButton.filledTonal(
          tooltip: 'Uno más',
          onPressed: () => widget.onCambio(valor + 1),
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}
