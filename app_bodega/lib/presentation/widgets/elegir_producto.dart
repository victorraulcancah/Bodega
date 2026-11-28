import 'package:flutter/material.dart';

import '../../domain/entities/producto.dart';
import '../components/components.dart';

/// Hoja para elegir UNA presentación de un producto (para ponerle un código).
/// Con [solo] se limita cuáles aparecen. Devuelve null si se cierra.
Future<Hallazgo?> elegirPresentacion(
  BuildContext context, {
  required List<Producto> productos,
  required String titulo,
  bool Function(Hallazgo)? solo,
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
  final bool Function(Hallazgo)? solo;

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

  /// Las presentaciones que se pueden elegir de un producto.
  List<Presentacion> _de(Producto producto) => [
    for (final p in producto.presentaciones)
      if (widget.solo?.call((producto: producto, presentacion: p)) ?? true) p,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final buscado = _busqueda.trim().toLowerCase();
    final visibles = [
      for (final producto in widget.productos)
        if (producto.nombre.toLowerCase().contains(buscado) &&
            _de(producto).isNotEmpty)
          producto,
    ];

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(widget.titulo, style: theme.textTheme.titleLarge),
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
              child: visibles.isEmpty
                  ? const Center(child: Text('No hay coincidencias.'))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      itemCount: visibles.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final producto = visibles[i];

                        return AppCard(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                producto.nombre,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                children: [
                                  for (final p in _de(producto))
                                    ActionChip(
                                      label: Text(p.nombre),
                                      onPressed: () => Navigator.pop(context, (
                                        producto: producto,
                                        presentacion: p,
                                      )),
                                    ),
                                ],
                              ),
                            ],
                          ),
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
