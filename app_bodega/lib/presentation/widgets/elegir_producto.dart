import 'package:flutter/material.dart';

import '../../domain/entities/producto.dart';

/// Hoja para buscar un producto y elegir una de sus presentaciones. Con [solo]
/// se limita cuáles aparecen. Devuelve null si se cierra.
Future<Hallazgo?> elegirPresentacion(
  BuildContext context, {
  required List<Producto> productos,
  required String titulo,
  bool Function(Presentacion)? solo,
}) => showModalBottomSheet<Hallazgo>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) =>
      _ElegirSheet(productos: productos, titulo: titulo, solo: solo),
);

class _ElegirSheet extends StatefulWidget {
  final List<Producto> productos;
  final String titulo;
  final bool Function(Presentacion)? solo;

  const _ElegirSheet({
    required this.productos,
    required this.titulo,
    this.solo,
  });

  @override
  State<_ElegirSheet> createState() => _ElegirSheetState();
}

class _ElegirSheetState extends State<_ElegirSheet> {
  String _busqueda = '';

  @override
  Widget build(BuildContext context) {
    final buscado = _busqueda.trim().toLowerCase();
    final opciones = <Hallazgo>[
      for (final producto in widget.productos)
        if (producto.nombre.toLowerCase().contains(buscado))
          for (final presentacion in producto.presentaciones)
            if (widget.solo?.call(presentacion) ?? true)
              (producto: producto, presentacion: presentacion),
    ];

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.titulo,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    onChanged: (v) => setState(() => _busqueda = v),
                    decoration: const InputDecoration(
                      hintText: 'Buscar producto',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: opciones.isEmpty
                  ? const Center(child: Text('No hay coincidencias.'))
                  : ListView.builder(
                      itemCount: opciones.length,
                      itemBuilder: (context, i) {
                        final opcion = opciones[i];
                        return ListTile(
                          title: Text(opcion.producto.nombre),
                          subtitle: Text(opcion.presentacion.nombre),
                          onTap: () => Navigator.pop(context, opcion),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
