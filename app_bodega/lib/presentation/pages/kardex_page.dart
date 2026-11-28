import 'package:flutter/material.dart';

import '../../domain/entities/producto.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../widgets/datos_remotos.dart';
import '../widgets/elegir_producto.dart';
import '../widgets/fila_movimiento.dart';
import '../widgets/periodo.dart';

/// Todo lo que entró y salió del almacén.
class KardexPage extends StatefulWidget {
  final AppModulo modulo;
  final CatalogoRepository catalogo;

  const KardexPage({super.key, required this.modulo, required this.catalogo});

  @override
  State<KardexPage> createState() => _KardexPageState();
}

class _KardexPageState extends State<KardexPage> {
  Periodo _periodo = Periodo.semana;
  TipoMovimiento? _tipo;
  Producto? _producto;

  CatalogoRepository get _catalogo => widget.catalogo;

  Future<void> _elegirProducto() async {
    final elegido = await elegirPresentacion(
      context,
      productos: _catalogo.productos,
      titulo: '¿De qué producto?',
      // Una por producto: aquí solo importa cuál es.
      solo: (h) => h.presentacion.esBase,
    );
    if (elegido != null && mounted) {
      setState(() => _producto = elegido.producto);
    }
  }

  @override
  Widget build(BuildContext context) {
    final producto = _producto;

    return Column(
      children: [
        AppPageHeader(
          icon: widget.modulo.iconoActivo,
          title: widget.modulo.titulo,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ElegirPeriodo(
                valor: _periodo,
                onCambio: (p) => setState(() => _periodo = p),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<TipoMovimiento?>(
                      initialValue: _tipo,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Movimiento',
                      ),
                      items: [
                        const DropdownMenuItem(child: Text('Todos')),
                        for (final t in TipoMovimiento.values)
                          DropdownMenuItem(value: t, child: Text(t.nombre)),
                      ],
                      onChanged: (t) => setState(() => _tipo = t),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: producto == null
                        ? OutlinedButton.icon(
                            onPressed: _elegirProducto,
                            icon: const Icon(Icons.search),
                            label: const Text('Producto'),
                          )
                        : InputChip(
                            label: Text(
                              producto.nombre,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onDeleted: () => setState(() => _producto = null),
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: DatosRemotos<List<Movimiento>>(
            key: ValueKey('$_periodo-$_tipo-${producto?.id}'),
            cargar: () => _catalogo.kardex(
              desde: _periodo.desde,
              hasta: _periodo.hasta,
              tipo: _tipo,
              productoId: producto?.id,
            ),
            builder: (context, movimientos, recargar) => RefreshIndicator(
              onRefresh: recargar,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
                children: [
                  if (movimientos.isEmpty)
                    const AppEmptyState(
                      icon: Icons.sync_alt,
                      title: 'Sin movimientos',
                      message: 'Cambia el periodo o los filtros.',
                    )
                  else
                    AppCard(
                      child: Column(
                        children: [
                          for (final m in movimientos)
                            FilaMovimiento(movimiento: m, conProducto: true),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
