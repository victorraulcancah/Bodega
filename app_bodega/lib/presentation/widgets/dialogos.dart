import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import 'boton_enviar.dart';
import 'hoja_formulario.dart';

/// Pregunta antes de algo que no se puede deshacer. true si se confirma.
Future<bool> confirmar(
  BuildContext context, {
  required String titulo,
  required String mensaje,
  String accion = 'Eliminar',
}) async {
  final respuesta = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(titulo),
      content: Text(mensaje),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(accion),
        ),
      ],
    ),
  );
  return respuesta ?? false;
}

/// Pide el motivo de una anulación y la hace sin cerrar la hoja, para que un
/// rechazo del servidor se lea ahí mismo. Devuelve el resultado de [anular].
Future<T?> pedirMotivo<T>(
  BuildContext context, {
  required String titulo,
  required String explicacion,
  required Future<T> Function(String motivo) anular,
  List<String> sugerencias = const [
    'Error al registrar',
    'Devolución',
    'El cliente desistió',
  ],
}) => abrirFormulario<T>(
  context,
  titulo: titulo,
  builder: (_) => _Motivo<T>(
    explicacion: explicacion,
    anular: anular,
    sugerencias: sugerencias,
  ),
);

class _Motivo<T> extends StatefulWidget {
  final String explicacion;
  final Future<T> Function(String motivo) anular;
  final List<String> sugerencias;

  const _Motivo({
    required this.explicacion,
    required this.anular,
    required this.sugerencias,
  });

  @override
  State<_Motivo<T>> createState() => _MotivoState<T>();
}

class _MotivoState<T> extends State<_Motivo<T>> {
  final _motivo = TextEditingController();

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(widget.explicacion),
      const SizedBox(height: 12),
      TextField(
        key: const Key('motivo'),
        controller: _motivo,
        textCapitalization: TextCapitalization.sentences,
        maxLength: 150,
        decoration: const InputDecoration(labelText: 'Motivo', counterText: ''),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          for (final texto in widget.sugerencias)
            ActionChip(
              label: Text(texto),
              onPressed: () => setState(() => _motivo.text = texto),
            ),
        ],
      ),
      const SizedBox(height: 16),
      BotonEnviar(
        texto: 'Anular',
        enviar: () async {
          final motivo = _motivo.text.trim();
          if (motivo.isEmpty) throw const ApiException('Escribe el motivo.');

          final resultado = await widget.anular(motivo);
          if (context.mounted) Navigator.pop(context, resultado);
        },
      ),
    ],
  );
}
