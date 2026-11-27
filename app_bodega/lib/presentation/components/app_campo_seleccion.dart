import 'package:flutter/material.dart';

/// Lista desplegable con un botón "+" para crear una opción en el momento
/// (marca, categoría...). Con [alAgregar] en null no se puede crear.
class AppCampoSeleccion extends StatelessWidget {
  final String etiqueta;
  final List<String> opciones;
  final String? valor;
  final ValueChanged<String?> onChanged;

  /// Recibe el nombre escrito en el diálogo.
  final ValueChanged<String>? alAgregar;

  /// Texto cuando todavía no se puede elegir ("Elige primero la marca").
  final String? ayuda;

  const AppCampoSeleccion({
    super.key,
    required this.etiqueta,
    required this.opciones,
    required this.valor,
    required this.onChanged,
    this.alAgregar,
    this.ayuda,
  });

  Future<void> _crear(BuildContext context) async {
    final nombre = await showDialog<String>(
      context: context,
      builder: (context) =>
          _DialogoNombre(titulo: 'Crear ${etiqueta.toLowerCase()}'),
    );
    if (nombre != null && nombre.trim().isNotEmpty) alAgregar!(nombre.trim());
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            // La clave hace que el campo se actualice si el valor cambia desde fuera.
            key: ValueKey('$etiqueta-$valor-${opciones.length}'),
            initialValue: valor,
            isExpanded: true,
            decoration: InputDecoration(labelText: etiqueta, helperText: ayuda),
            items: [
              for (final opcion in opciones)
                DropdownMenuItem(
                  value: opcion,
                  child: Text(opcion, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: opciones.isEmpty ? null : onChanged,
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filledTonal(
          tooltip: 'Crear ${etiqueta.toLowerCase()}',
          onPressed: alAgregar == null ? null : () => _crear(context),
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}

class _DialogoNombre extends StatefulWidget {
  final String titulo;

  const _DialogoNombre({required this.titulo});

  @override
  State<_DialogoNombre> createState() => _DialogoNombreState();
}

class _DialogoNombreState extends State<_DialogoNombre> {
  final _nombre = TextEditingController();

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.titulo),
      content: TextField(
        controller: _nombre,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Nombre'),
        onSubmitted: (texto) => Navigator.pop(context, texto),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _nombre.text),
          child: const Text('Crear'),
        ),
      ],
    );
  }
}
