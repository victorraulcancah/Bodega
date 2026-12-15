import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../domain/entities/producto.dart';
import '../../domain/logic/medidas.dart';
import '../../domain/repositories/catalogo_repository.dart';
import 'boton_enviar.dart';
import 'hoja_formulario.dart';
import 'numeros.dart';

/// Corregir el stock después de contar. true si se guardó.
Future<bool> pedirAjuste(
  BuildContext context, {
  required CatalogoRepository catalogo,
  required Producto producto,
}) async {
  final listo = await abrirFormulario<bool>(
    context,
    titulo: 'Ajustar stock',
    builder: (_) => _Ajuste(catalogo: catalogo, producto: producto),
  );
  return listo ?? false;
}

class _Ajuste extends StatefulWidget {
  final CatalogoRepository catalogo;
  final Producto producto;

  const _Ajuste({required this.catalogo, required this.producto});

  @override
  State<_Ajuste> createState() => _AjusteState();
}

class _AjusteState extends State<_Ajuste> {
  final _stock = TextEditingController();
  final _motivo = TextEditingController();

  @override
  void dispose() {
    _stock.dispose();
    _motivo.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final contado = leerNumero(_stock.text);
    if (contado == null || contado < 0) {
      throw const ApiException('Escribe cuánto hay.');
    }
    if (_motivo.text.trim().isEmpty) {
      throw const ApiException('Escribe el motivo.');
    }
    await widget.catalogo.ajustar(
      widget.producto.id,
      contado,
      _motivo.text.trim(),
    );
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.producto;
    final simbolo = p.unidadBase.simbolo;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(p.nombre, style: Theme.of(context).textTheme.titleMedium),
        Text('Ahora figura ${textoCantidad(p.stock)} $simbolo'),
        const SizedBox(height: 12),
        TextField(
          key: const Key('ajuste-stock'),
          controller: _stock,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: soloDecimal,
          decoration: InputDecoration(labelText: '¿Cuánto hay? ($simbolo)'),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('ajuste-motivo'),
          controller: _motivo,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Motivo'),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final texto in const [
              'Conteo',
              'Se malogró',
              'Vencido',
              'Consumo propio',
            ])
              ActionChip(
                label: Text(texto),
                onPressed: () => setState(() => _motivo.text = texto),
              ),
          ],
        ),
        const SizedBox(height: 16),
        BotonEnviar(texto: 'Guardar ajuste', enviar: _guardar),
      ],
    );
  }
}
