import 'package:flutter/material.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/producto.dart';
import '../../domain/logic/reglas_inventario.dart';
import '../../domain/repositories/catalogo_repository.dart';
import 'numeros.dart';

/// Hoja para registrar una compra o una venta, mostrando antes de confirmar lo
/// que va a pasar con el stock, el costo y la ganancia.
Future<void> abrirOperacion(
  BuildContext context, {
  required CatalogoRepository catalogo,
  required int productoId,
  required TipoMovimiento tipo,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) =>
      _OperacionSheet(catalogo: catalogo, productoId: productoId, tipo: tipo),
);

class _OperacionSheet extends StatefulWidget {
  final CatalogoRepository catalogo;
  final int productoId;
  final TipoMovimiento tipo;

  const _OperacionSheet({
    required this.catalogo,
    required this.productoId,
    required this.tipo,
  });

  @override
  State<_OperacionSheet> createState() => _OperacionSheetState();
}

class _OperacionSheetState extends State<_OperacionSheet> {
  late final Producto _producto = widget.catalogo.producto(widget.productoId);
  late final List<Presentacion> _opciones = _producto.presentaciones
      .where((p) => _esCompra ? p.seCompra : p.seVende)
      .toList();
  late Presentacion _presentacion = _opciones.first;
  final _cantidad = TextEditingController(text: '1');

  /// En la compra, lo pagado en total; en la venta, el precio de cada una.
  final _monto = TextEditingController();

  bool get _esCompra => widget.tipo == TipoMovimiento.compra;

  @override
  void initState() {
    super.initState();
    _ponerPrecio();
  }

  void _ponerPrecio() {
    if (!_esCompra) _monto.text = _presentacion.precioVenta.toStringAsFixed(2);
  }

  @override
  void dispose() {
    _cantidad.dispose();
    _monto.dispose();
    super.dispose();
  }

  /// Aplica las reglas sin guardar: de aquí salen la vista previa y los errores.
  ({Resultado? resultado, String? error}) _simular() {
    final cantidad = leerNumero(_cantidad.text) ?? 0;
    final monto = leerNumero(_monto.text) ?? 0;
    try {
      return (
        resultado: _esCompra
            ? registrarCompra(_producto, _presentacion, cantidad, monto)
            : registrarVenta(_producto, _presentacion, cantidad, precio: monto),
        error: null,
      );
    } on ErrorInventario catch (e) {
      return (resultado: null, error: e.mensaje);
    }
  }

  void _confirmar() {
    final cantidad = leerNumero(_cantidad.text)!;
    final monto = leerNumero(_monto.text)!;
    if (_esCompra) {
      widget.catalogo.comprar(
        widget.productoId,
        _presentacion,
        cantidad,
        monto,
      );
    } else {
      widget.catalogo.vender(widget.productoId, _presentacion, cantidad, monto);
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final simulacion = _simular();
    final resultado = simulacion.resultado;
    final simbolo = _producto.unidadBase.simbolo;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _esCompra ? 'Registrar compra' : 'Registrar venta',
              style: theme.textTheme.titleLarge,
            ),
            Text(_producto.nombre, style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final p in _opciones)
                  ChoiceChip(
                    label: Text(p.nombre),
                    selected: p == _presentacion,
                    onSelected: (_) => setState(() {
                      _presentacion = p;
                      _ponerPrecio();
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('operacion-cantidad'),
              controller: _cantidad,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Cantidad (${_presentacion.nombre})',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('operacion-monto'),
              controller: _monto,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: _esCompra
                    ? 'Total pagado'
                    : 'Precio por ${_presentacion.nombre}',
                prefixText: 'S/ ',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            if (resultado == null)
              Text(
                simulacion.error!,
                style: TextStyle(color: theme.colorScheme.error),
              )
            else
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: theme.colorScheme.onPrimaryContainer),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_esCompra ? 'Entran' : 'Salen'} '
                        '${textoCantidad(resultado.movimiento.unidadesBase)} $simbolo',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'Stock quedará en ${describirStock(resultado.producto)}',
                      ),
                      if (_esCompra)
                        Text(
                          'Costo promedio: ${formatMoney(resultado.producto.costoPromedio)} por $simbolo',
                        )
                      else ...[
                        Text(
                          'Total a cobrar: ${formatMoney(resultado.movimiento.importe)}',
                        ),
                        Text(
                          'Ganancia: ${formatMoney(resultado.movimiento.ganancia!)}',
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: resultado == null ? null : _confirmar,
              child: Text(_esCompra ? 'Guardar compra' : 'Guardar venta'),
            ),
          ],
        ),
      ),
    );
  }
}
