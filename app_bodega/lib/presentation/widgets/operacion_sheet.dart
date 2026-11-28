import 'package:flutter/material.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/producto.dart';
import '../../domain/logic/reglas_inventario.dart';
import '../../domain/repositories/catalogo_repository.dart';
import 'numeros.dart';

/// Hoja para registrar una compra o una venta, mostrando antes de confirmar lo
/// que va a pasar con el stock, el costo y la ganancia.
///
/// Un producto a granel se vende suelto (por kilos, gramos o un monto en soles)
/// o por empaque entero (saco, quintal, arroba).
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

/// Cómo se indica cuánto se vende suelto.
enum _Modo { medida, chica, monto }

/// Las cantidades que más se piden, en kilos o litros.
const _fracciones = [
  ('¼', 0.25),
  ('½', 0.5),
  ('¾', 0.75),
  ('1', 1.0),
  ('2', 2.0),
  ('5', 5.0),
];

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
  late final Presentacion? _suelta = presentacionSuelta(_producto);
  late final List<Presentacion> _opciones = _armarOpciones();
  late Presentacion _presentacion = _opciones.first;

  /// Cuántos empaques, o cuántos kilos si se vende suelto.
  final _cantidad = TextEditingController(text: '1');

  /// En la compra, lo pagado en total; en la venta, el precio de cada empaque.
  final _monto = TextEditingController();
  final _chica = TextEditingController(text: '250');
  final _pedido = TextEditingController(text: '2');
  _Modo _modo = _Modo.medida;
  bool _redondear = true;

  bool get _esCompra => widget.tipo == TipoMovimiento.compra;

  bool get _esSuelto => !_esCompra && _presentacion == _suelta;

  /// En la venta a granel, lo suelto va primero y las fracciones con precio
  /// propio no se listan aparte: se aplican solas al elegir ese peso.
  List<Presentacion> _armarOpciones() {
    if (_esCompra) {
      return _producto.presentaciones.where((p) => p.seCompra).toList();
    }

    final suelta = _suelta;
    return [
      ?suelta,
      for (final p in _producto.presentaciones)
        if (p.seVende && p != suelta && (suelta == null || p.factor > 1)) p,
    ];
  }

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
    _chica.dispose();
    _pedido.dispose();
    super.dispose();
  }

  /// Aplica las reglas sin guardar: de aquí salen la vista previa y los errores.
  ({Resultado? resultado, String? error, String? regla}) _simular() {
    try {
      if (_esSuelto) return _simularSuelto();

      final cantidad = leerNumero(_cantidad.text) ?? 0;
      final monto = leerNumero(_monto.text) ?? 0;
      return (
        resultado: _esCompra
            ? registrarCompra(_producto, _presentacion, cantidad, monto)
            : registrarVenta(_producto, _presentacion, cantidad, precio: monto),
        error: null,
        regla: null,
      );
    } on ErrorInventario catch (e) {
      return (resultado: null, error: e.mensaje, regla: null);
    }
  }

  ({Resultado? resultado, String? error, String? regla}) _simularSuelto() {
    final chica = medidaChica(_producto.unidadBase);
    final double unidades;
    final Cobro cobro;

    switch (_modo) {
      case _Modo.medida:
        unidades = leerNumero(_cantidad.text) ?? 0;
        cobro = cobrarSuelto(_producto, unidades, redondear: _redondear);
      case _Modo.chica:
        final valor = leerNumero(_chica.text) ?? 0;
        if (valor != valor.roundToDouble()) {
          throw ErrorInventario(
            'Escribe ${chica.nombre.toLowerCase()} enteros.',
          );
        }
        unidades = valor / chica.porUnidad;
        cobro = cobrarSuelto(_producto, unidades, redondear: _redondear);
      case _Modo.monto:
        final pedido = leerNumero(_pedido.text) ?? 0;
        if (pedido <= 0) {
          throw const ErrorInventario('Escribe cuánto pide el cliente.');
        }
        unidades = medidaPorMonto(_producto, pedido);
        cobro = (importe: pedido, regla: 'lo que alcanza con ese monto');
    }

    return (
      resultado: registrarVentaSuelta(_producto, unidades, cobro.importe),
      error: null,
      regla: cobro.regla,
    );
  }

  void _confirmar(Resultado simulado) {
    final id = widget.productoId;
    if (_esSuelto) {
      widget.catalogo.venderSuelto(
        id,
        simulado.movimiento.unidadesBase,
        simulado.movimiento.importe,
      );
    } else {
      final cantidad = leerNumero(_cantidad.text)!;
      final monto = leerNumero(_monto.text)!;
      _esCompra
          ? widget.catalogo.comprar(id, _presentacion, cantidad, monto)
          : widget.catalogo.vender(id, _presentacion, cantidad, monto);
    }
    Navigator.pop(context);
  }

  Widget _numero(
    String clave,
    TextEditingController control,
    String etiqueta, {
    bool soles = false,
  }) => TextField(
    key: Key(clave),
    controller: control,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(
      labelText: etiqueta,
      prefixText: soles ? 'S/ ' : null,
    ),
    onChanged: (_) => setState(() {}),
  );

  /// Los campos de la venta suelta.
  List<Widget> _camposSueltos() {
    final unidad = _producto.unidadBase;
    final chica = medidaChica(unidad);

    return [
      SegmentedButton<_Modo>(
        showSelectedIcon: false,
        selected: {_modo},
        onSelectionChanged: (s) => setState(() => _modo = s.first),
        segments: [
          ButtonSegment(value: _Modo.medida, label: Text('${unidad.nombre}s')),
          ButtonSegment(value: _Modo.chica, label: Text(chica.nombre)),
          const ButtonSegment(value: _Modo.monto, label: Text('Por S/')),
        ],
      ),
      const SizedBox(height: 12),
      switch (_modo) {
        _Modo.medida => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final (texto, valor) in _fracciones)
                  ChoiceChip(
                    label: Text('$texto ${unidad.simbolo}'),
                    selected: leerNumero(_cantidad.text) == valor,
                    onSelected: (_) =>
                        setState(() => _cantidad.text = textoCantidad(valor)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _numero(
              'operacion-cantidad',
              _cantidad,
              '${unidad.nombre}s (${unidad.simbolo})',
            ),
          ],
        ),
        _Modo.chica => _numero(
          'operacion-chica',
          _chica,
          '${chica.nombre} (${chica.simbolo})',
        ),
        _Modo.monto => _numero(
          'operacion-pedido',
          _pedido,
          'El cliente pide',
          soles: true,
        ),
      },
      if (_modo != _Modo.monto)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Redondear a S/ 0.10 a favor del cliente'),
          value: _redondear,
          onChanged: (v) => setState(() => _redondear = v),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final simulacion = _simular();
    final resultado = simulacion.resultado;
    final unidad = _producto.unidadBase;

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
                    label: Text(
                      !_esCompra && p == _suelta ? 'Suelto' : p.nombre,
                    ),
                    selected: p == _presentacion,
                    onSelected: (_) => setState(() {
                      _presentacion = p;
                      _cantidad.text = '1';
                      _ponerPrecio();
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_esSuelto)
              ..._camposSueltos()
            else ...[
              _numero(
                'operacion-cantidad',
                _cantidad,
                'Cantidad (${_presentacion.nombre})',
              ),
              const SizedBox(height: 12),
              _numero(
                'operacion-monto',
                _monto,
                _esCompra
                    ? 'Total pagado'
                    : 'Precio por ${_presentacion.nombre}',
                soles: true,
              ),
            ],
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
                        '${describirMedida(unidad, resultado.movimiento.unidadesBase)}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'Stock quedará en ${describirStock(resultado.producto)}',
                      ),
                      if (_esCompra)
                        Text(
                          'Costo promedio: ${formatMoney(resultado.producto.costoPromedio)} por ${unidad.simbolo}',
                        )
                      else ...[
                        Text(
                          'Total a cobrar: ${formatMoney(resultado.movimiento.importe)}',
                        ),
                        if (simulacion.regla != null)
                          Text('Precio: ${simulacion.regla}'),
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
              onPressed: resultado == null ? null : () => _confirmar(resultado),
              child: Text(_esCompra ? 'Guardar compra' : 'Guardar venta'),
            ),
          ],
        ),
      ),
    );
  }
}
