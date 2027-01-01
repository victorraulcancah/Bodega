import 'package:flutter/material.dart';

import '../../domain/entities/producto.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../widgets/elegir_producto.dart';
import '../widgets/fila_movimiento.dart';
import '../widgets/filtros.dart';
import '../widgets/paginas.dart';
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
  String _busqueda = '';

  CatalogoRepository get _catalogo => widget.catalogo;

  /// Cuántos filtros están puestos: lo que no es lo de siempre.
  int get _filtros =>
      (_periodo == Periodo.semana ? 0 : 1) +
      (_tipo == null ? 0 : 1) +
      (_producto == null ? 0 : 1);

  Future<void> _filtrar() async {
    final nuevo =
        await pedirFiltros<
          ({Periodo periodo, TipoMovimiento? tipo, Producto? producto})
        >(
          context,
          actual: (periodo: _periodo, tipo: _tipo, producto: _producto),
          vacio: (periodo: Periodo.semana, tipo: null, producto: null),
          campos: (valor, cambiar) => [
            FiltroOpciones<Periodo>(
              etiqueta: 'Periodo',
              valor: valor.periodo,
              opciones: [for (final p in Periodo.values) (p, p.nombre)],
              onCambio: (p) => cambiar((
                periodo: p,
                tipo: valor.tipo,
                producto: valor.producto,
              )),
            ),
            FiltroOpciones<TipoMovimiento?>(
              etiqueta: 'Movimiento',
              valor: valor.tipo,
              opciones: [
                (null, 'Todos'),
                for (final t in TipoMovimiento.values) (t, t.nombre),
              ],
              onCambio: (t) => cambiar((
                periodo: valor.periodo,
                tipo: t,
                producto: valor.producto,
              )),
            ),
            FiltroSeccion(
              etiqueta: 'Producto',
              hijo: valor.producto == null
                  ? OutlinedButton.icon(
                      onPressed: () async {
                        final elegido = await _elegirProducto();
                        if (elegido != null) {
                          cambiar((
                            periodo: valor.periodo,
                            tipo: valor.tipo,
                            producto: elegido,
                          ));
                        }
                      },
                      icon: const Icon(Icons.search),
                      label: const Text('Elegir producto'),
                    )
                  : InputChip(
                      label: Text(
                        valor.producto!.nombre,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onDeleted: () => cambiar((
                        periodo: valor.periodo,
                        tipo: valor.tipo,
                        producto: null,
                      )),
                    ),
            ),
          ],
        );
    if (nuevo == null || !mounted) return;

    setState(() {
      _periodo = nuevo.periodo;
      _tipo = nuevo.tipo;
      _producto = nuevo.producto;
    });
  }

  Future<Producto?> _elegirProducto() async {
    final elegido = await elegirPresentacion(
      context,
      productos: _catalogo.productos,
      titulo: '¿De qué producto?',
      // Una por producto: aquí solo importa cuál es.
      solo: (h) => h.presentacion.esBase,
    );
    return elegido?.producto;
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
          child: BarraBusqueda(
            hint: 'Buscar producto',
            onChanged: (v) => setState(() => _busqueda = v),
            filtros: _filtros,
            onFiltros: _filtrar,
          ),
        ),
        Expanded(
          child: DatosPorPaginas<Movimiento>(
            key: ValueKey('$_periodo-$_tipo-${producto?.id}'),
            pedir: (pagina) => _catalogo.kardex(
              desde: _periodo.desde,
              hasta: _periodo.hasta,
              tipo: _tipo,
              productoId: producto?.id,
              pagina: pagina,
            ),
            id: (movimiento) => movimiento.id ?? movimiento,
            todo: _busqueda.trim().isNotEmpty,
            builder: (context, todos, recargar, pie) {
              final movimientos = [
                for (final m in todos)
                  if (m.producto.toLowerCase().contains(
                    _busqueda.trim().toLowerCase(),
                  ))
                    m,
              ];

              return RefreshIndicator(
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
                    ?pie,
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
