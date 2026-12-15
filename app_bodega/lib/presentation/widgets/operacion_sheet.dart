import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../core/utils/referencia.dart';
import '../../domain/entities/cotizacion.dart';
import '../../domain/entities/lineas.dart';
import '../../domain/entities/producto.dart';
import '../../domain/logic/medidas.dart';
import '../../domain/repositories/compras_repository.dart';
import '../../domain/repositories/ventas_repository.dart';
import '../state/cotizador.dart';
import 'numeros.dart';

/// Hoja para registrar la compra de un producto: muestra antes de confirmar cómo
/// quedan el stock y el costo, y la guarda.
Future<void> abrirCompra(
  BuildContext context, {
  required ComprasRepository compras,
  required Producto producto,
}) => _mostrar<void>(context, _OperacionSheet.compra(producto, compras));

/// Hoja para elegir cuánto se vende de un producto: suelto (por kilos, gramos o
/// un monto en soles) o por empaque entero. No guarda nada: devuelve la línea
/// para la venta.
///
/// Con [cotizar] la vista previa se pide de otra forma (al corregir una venta).
Future<LineaVenta?> pedirLineaVenta(
  BuildContext context, {
  required VentasRepository ventas,
  required Producto producto,
  required bool puedeRebajar,
  Future<Cotizacion> Function(LineaVenta linea)? cotizar,
}) => _mostrar<LineaVenta>(
  context,
  _OperacionSheet.venta(
    producto,
    ventas,
    puedeRebajar: puedeRebajar,
    cotizar: cotizar,
  ),
);

Future<T?> _mostrar<T>(BuildContext context, Widget hoja) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => hoja,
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

  /// Una de las dos viene: dice si es compra o venta.
  final ComprasRepository? compras;
  final VentasRepository? ventas;

  /// Si puede cobrar un precio distinto al de lista.
  final bool puedeRebajar;

  /// Otra forma de pedir la vista previa de una venta.
  final Future<Cotizacion> Function(LineaVenta linea)? cotizar;

  const _OperacionSheet.compra(this.producto, ComprasRepository this.compras)
    : ventas = null,
      puedeRebajar = false,
      cotizar = null;

  const _OperacionSheet.venta(
    this.producto,
    VentasRepository this.ventas, {
    required this.puedeRebajar,
    this.cotizar,
  }) : compras = null;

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
  final _cotizador = Cotizador();
  ModoSuelto _modo = ModoSuelto.medida;
  bool _redondear = true;
  bool _guardando = false;
  String? _errorAlGuardar;

  /// Para no registrar dos veces la misma compra al reintentar.
  String _referencia = nuevaReferencia();

  bool get _esCompra => widget.compras != null;

  bool get _esSuelto => !_esCompra && _presentacion.id == _suelta?.id;

  /// En la venta a granel, lo suelto va primero y las fracciones con precio
  /// propio no se listan aparte: se aplican solas al elegir ese peso.
  List<Presentacion> _armarOpciones() {
    if (_esCompra) {
      final seCompran = _producto.presentaciones
          .where((p) => p.seCompra)
          .toList();
      return seCompran.isNotEmpty
          ? seCompran
          : _producto.presentaciones.where((p) => p.factor >= 1).toList();
    }

    final suelta = _suelta;
    return [
      ?suelta,
      for (final p in _producto.presentaciones)
        if (p.seVende && p.id != suelta?.id && (suelta == null || p.factor > 1))
          p,
    ];
  }

  @override
  void initState() {
    super.initState();
    _ponerPrecio();
    _cotizar();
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
    _cotizador.dispose();
    super.dispose();
  }

  LineaCompra _lineaCompra() => LineaCompra(
    producto: _producto,
    presentacion: _presentacion,
    cantidad: leerNumero(_cantidad.text) ?? 0,
    costoTotal: leerNumero(_monto.text) ?? 0,
  );

  LineaVenta _lineaVenta() {
    if (_esSuelto) {
      final texto = switch (_modo) {
        ModoSuelto.medida => _cantidad.text,
        ModoSuelto.chica => _chica.text,
        ModoSuelto.monto => _pedido.text,
      };
      return LineaVenta.suelta(
        producto: _producto,
        presentacion: _presentacion,
        cantidad: 0,
        suelto: PedidoSuelto(
          _modo,
          leerNumero(texto) ?? 0,
          redondear: _redondear,
        ),
        importe: 0,
      );
    }

    final precio = leerNumero(_monto.text) ?? 0;
    return LineaVenta(
      producto: _producto,
      presentacion: _presentacion,
      cantidad: leerNumero(_cantidad.text) ?? 0,
      precio: precio == _presentacion.precioVenta ? null : precio,
    );
  }

  /// Pide al servidor la vista previa de lo que está escrito.
  void _cotizar() {
    final compras = widget.compras;

    if (compras != null) {
      final linea = _lineaCompra();
      if (linea.cantidad <= 0) {
        _cotizador.fallar('Escribe una cantidad mayor que cero.');
      } else if (linea.total <= 0) {
        _cotizador.fallar('Escribe cuánto pagaste.');
      } else {
        _cotizador.pedir(() => compras.cotizar([linea]));
      }
      return;
    }

    final linea = _lineaVenta();
    final cantidad = linea.suelto?.valor ?? linea.cantidad;
    if (cantidad <= 0) {
      _cotizador.fallar('Escribe una cantidad mayor que cero.');
    } else if (linea.suelto == null && linea.precioUnitario <= 0) {
      _cotizador.fallar('Falta el precio de venta.');
    } else {
      _cotizador.pedir(
        () => widget.cotizar?.call(linea) ?? widget.ventas!.cotizar([linea]),
      );
    }
  }

  void _cambiar([VoidCallback? cambio]) {
    setState(() {
      cambio?.call();
      _errorAlGuardar = null;
      _referencia = nuevaReferencia();
    });
    _cotizar();
  }

  Future<void> _confirmar(LineaCotizada cotizada) async {
    final compras = widget.compras;

    if (compras == null) {
      final linea = _lineaVenta();
      Navigator.pop(
        context,
        linea.suelto == null
            ? linea
            : LineaVenta.suelta(
                producto: _producto,
                presentacion: _presentacion,
                cantidad: cotizada.unidadesBase,
                suelto: linea.suelto!,
                importe: cotizada.importe,
              ),
      );
      return;
    }

    setState(() {
      _guardando = true;
      _errorAlGuardar = null;
    });
    try {
      await compras.registrar([_lineaCompra()], referencia: _referencia);
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _errorAlGuardar = e.mensaje;
        });
      }
    }
  }

  Widget _numero(
    String clave,
    TextEditingController control,
    String etiqueta, {
    bool soles = false,
    bool fijo = false,
  }) => TextField(
    key: Key(clave),
    controller: control,
    readOnly: fijo,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: soloDecimal,
    decoration: InputDecoration(
      labelText: etiqueta,
      prefixText: soles ? 'S/ ' : null,
    ),
    onChanged: (_) => _cambiar(),
  );

  /// Los campos de la venta suelta.
  List<Widget> _camposSueltos() {
    final unidad = _producto.unidadBase;
    final chica = medidaChica(unidad);

    return [
      SegmentedButton<ModoSuelto>(
        showSelectedIcon: false,
        selected: {_modo},
        onSelectionChanged: (s) => _cambiar(() => _modo = s.first),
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
                        _cambiar(() => _cantidad.text = textoCantidad(valor)),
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
          onChanged: (v) => _cambiar(() => _redondear = v),
        ),
    ];
  }

  Widget _vistaPrevia(ThemeData theme, LineaCotizada linea) {
    final unidad = _producto.unidadBase;

    return Container(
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
              '${describirMedida(unidad, linea.unidadesBase)}',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            Text(
              'Stock quedará en '
              '${describirStock(_producto.conStock(linea.stockResultante))}',
            ),
            if (_esCompra) ...[
              if (linea.costoPromedio != null)
                Text(
                  'Costo promedio: ${formatMoney(linea.costoPromedio!)} '
                  'por ${unidad.simbolo}',
                ),
            ] else ...[
              Text('Total a cobrar: ${formatMoney(linea.importe)}'),
              if (linea.regla != null) Text('Precio: ${linea.regla}'),
              if (linea.ganancia != null)
                Text('Ganancia: ${formatMoney(linea.ganancia!)}'),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = TextStyle(color: theme.colorScheme.error);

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
                      !_esCompra && p.id == _suelta?.id ? 'Suelto' : p.nombre,
                    ),
                    selected: p.id == _presentacion.id,
                    onSelected: (_) => _cambiar(() {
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
                fijo: !_esCompra && !widget.puedeRebajar,
              ),
            ],
            const SizedBox(height: 12),
            ListenableBuilder(
              listenable: _cotizador,
              builder: (context, _) {
                final linea = _cotizador.resultado?.lineas.firstOrNull;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_cotizador.calculando)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: LinearProgressIndicator(),
                      ),
                    if (_cotizador.error != null)
                      Text(_cotizador.error!, style: error),
                    if (linea != null) _vistaPrevia(theme, linea),
                    if (_errorAlGuardar != null) ...[
                      const SizedBox(height: 8),
                      Text(_errorAlGuardar!, style: error),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: linea == null || _guardando
                          ? null
                          : () => _confirmar(linea),
                      child: Text(
                        _guardando
                            ? 'Guardando…'
                            : _esCompra
                            ? 'Guardar compra'
                            : 'Agregar a la venta',
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
