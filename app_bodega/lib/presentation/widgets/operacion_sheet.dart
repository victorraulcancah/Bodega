import 'package:flutter/material.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/producto.dart';
import '../../domain/logic/reglas_inventario.dart';
import '../../domain/logic/venta.dart';
import '../../domain/repositories/catalogo_repository.dart';
import 'numeros.dart';

/// Lo que se anotó en la hoja de compra.
typedef _Compra = ({Presentacion presentacion, double cantidad, double total});

/// Hoja para registrar la compra de un producto: muestra antes de confirmar cómo
/// quedan el stock y el costo, y la guarda.
Future<void> abrirCompra(
  BuildContext context, {
  required CatalogoRepository catalogo,
  required int productoId,
}) async {
  final compra = await _mostrar<_Compra>(
    context,
    catalogo.producto(productoId),
    TipoMovimiento.compra,
  );
  if (compra == null) return;

  catalogo.comprar(
    productoId,
    compra.presentacion,
    compra.cantidad,
    compra.total,
  );
}

/// Hoja para elegir cuánto se vende de un producto: suelto (por kilos, gramos o
/// un monto en soles) o por empaque entero. No guarda nada: devuelve la línea
/// para la venta.
Future<LineaVenta?> pedirLineaVenta(
  BuildContext context, {
  required Producto producto,
}) => _mostrar<LineaVenta>(context, producto, TipoMovimiento.venta);

Future<T?> _mostrar<T>(
  BuildContext context,
  Producto producto,
  TipoMovimiento tipo,
) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _OperacionSheet(producto: producto, tipo: tipo),
);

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
  final Producto producto;
  final TipoMovimiento tipo;

  const _OperacionSheet({required this.producto, required this.tipo});

  @override
  State<_OperacionSheet> createState() => _OperacionSheetState();
}

class _OperacionSheetState extends State<_OperacionSheet> {
  Producto get _producto => widget.producto;
  late final Presentacion? _suelta = presentacionSuelta(_producto);
  late final List<Presentacion> _opciones = _armarOpciones();
  late Presentacion _presentacion = _opciones.first;

  /// Cuántos empaques, o cuántos kilos si se vende suelto.
  final _cantidad = TextEditingController(text: '1');

  /// En la compra, lo pagado en total; en la venta, el precio de cada empaque.
  final _monto = TextEditingController();
  final _chica = TextEditingController(text: '250');
  final _pedido = TextEditingController(text: '2');
  ModoSuelto _modo = ModoSuelto.medida;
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
    final texto = switch (_modo) {
      ModoSuelto.medida => _cantidad.text,
      ModoSuelto.chica => _chica.text,
      ModoSuelto.monto => _pedido.text,
    };
    final pesada = pesarSuelto(
      _producto,
      _modo,
      leerNumero(texto) ?? 0,
      redondear: _redondear,
    );

    return (
      resultado: registrarVentaSuelta(
        _producto,
        pesada.unidades,
        pesada.cobro.importe,
      ),
      error: null,
      regla: pesada.cobro.regla,
    );
  }

  /// Devuelve a quien abrió la hoja lo que se anotó.
  void _confirmar(Resultado simulado) {
    final movimiento = simulado.movimiento;
    final Object respuesta;

    if (_esCompra) {
      respuesta = (
        presentacion: _presentacion,
        cantidad: movimiento.cantidad,
        total: movimiento.importe,
      );
    } else if (_esSuelto) {
      respuesta = LineaVenta.suelta(
        productoId: _producto.id,
        presentacion: _presentacion,
        cantidad: movimiento.unidadesBase,
        importe: movimiento.importe,
      );
    } else {
      respuesta = LineaVenta(
        productoId: _producto.id,
        presentacion: _presentacion,
        cantidad: movimiento.cantidad,
        precio: leerNumero(_monto.text)!,
      );
    }
    Navigator.pop(context, respuesta);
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
      SegmentedButton<ModoSuelto>(
        showSelectedIcon: false,
        selected: {_modo},
        onSelectionChanged: (s) => setState(() => _modo = s.first),
        segments: [
          ButtonSegment(
            value: ModoSuelto.medida,
            label: Text('${unidad.nombre}s'),
          ),
          ButtonSegment(value: ModoSuelto.chica, label: Text(chica.nombre)),
          const ButtonSegment(value: ModoSuelto.monto, label: Text('Por S/')),
        ],
      ),
      const SizedBox(height: 12),
      switch (_modo) {
        ModoSuelto.medida => Column(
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
        ModoSuelto.chica => _numero(
          'operacion-chica',
          _chica,
          '${chica.nombre} (${chica.simbolo})',
        ),
        ModoSuelto.monto => _numero(
          'operacion-pedido',
          _pedido,
          'El cliente pide',
          soles: true,
        ),
      },
      if (_modo != ModoSuelto.monto)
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
              _esCompra ? 'Registrar compra' : 'Vender',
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
              child: Text(_esCompra ? 'Guardar compra' : 'Agregar a la venta'),
            ),
          ],
        ),
      ),
    );
  }
}
