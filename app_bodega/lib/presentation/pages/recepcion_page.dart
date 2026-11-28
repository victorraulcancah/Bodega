import 'package:flutter/material.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/producto.dart';
import '../../domain/logic/recepcion.dart';
import '../../domain/logic/reglas_inventario.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../components/components.dart';
import '../utils/barcode_scanner.dart';
import '../widgets/campo_codigo.dart';
import '../widgets/codigo_nuevo.dart';
import '../widgets/elegir_producto.dart';
import '../widgets/numeros.dart';

/// Recibir mercadería comprada: se lee el código de cada cosa que llega (o se
/// elige de la lista), se revisan cantidades y costos, y se confirma todo junto.
class RecepcionPage extends StatefulWidget {
  final CatalogoRepository catalogo;

  /// Abre la cámara apenas entra.
  final bool escanearAlAbrir;

  const RecepcionPage({
    super.key,
    required this.catalogo,
    this.escanearAlAbrir = false,
  });

  @override
  State<RecepcionPage> createState() => _RecepcionPageState();
}

class _RecepcionPageState extends State<RecepcionPage> {
  final _codigo = TextEditingController();
  final _foco = FocusNode();
  List<LineaCompra> _lineas = [];
  String? _error;

  CatalogoRepository get _catalogo => widget.catalogo;

  double get _total => _lineas.fold(0, (suma, l) => suma + l.total);

  @override
  void initState() {
    super.initState();
    if (widget.escanearAlAbrir) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _escanear());
    }
  }

  @override
  void dispose() {
    _codigo.dispose();
    _foco.dispose();
    super.dispose();
  }

  Future<void> _escanear() async {
    final codigo = await BarcodeScanner.scan(context);
    if (codigo != null && mounted) await _leer(codigo);
  }

  void _agregar(Hallazgo hallazgo) => setState(() {
    _lineas = agregarLectura(_lineas, hallazgo);
    _error = null;
  });

  Future<void> _leer(String codigo) async {
    _codigo.clear();
    final hallazgo = _catalogo.buscarPorCodigo(codigo);

    if (hallazgo != null) {
      _agregar(hallazgo);
      // Deja el campo listo para la siguiente lectura de la pistola.
      _foco.requestFocus();
      return;
    }

    final registrado = await registrarCodigoNuevo(
      context,
      catalogo: _catalogo,
      codigo: codigo,
    );
    if (registrado != null && mounted) _agregar(registrado);
  }

  Future<void> _elegirSinCodigo() async {
    final elegido = await elegirPresentacion(
      context,
      productos: _catalogo.productos,
      titulo: '¿Qué llegó?',
      // Las fracciones (¼ kg) son solo para vender.
      solo: (p) => p.factor >= 1,
    );
    if (elegido != null && mounted) _agregar(elegido);
  }

  void _confirmar() {
    try {
      final cuantos = _lineas.length;
      final total = _total;
      _catalogo.recibir(_lineas);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          // Deja libre la esquina del botón "Acciones".
          margin: const EdgeInsets.fromLTRB(16, 0, 96, 16),
          content: Text(
            'Compra registrada: $cuantos '
            '${cuantos == 1 ? 'producto' : 'productos'} por '
            '${formatMoney(total)}.',
          ),
        ),
      );
      Navigator.pop(context);
    } on ErrorInventario catch (e) {
      setState(() => _error = e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: Column(
        children: [
          AppPageHeader(
            icon: Icons.local_shipping,
            title: 'Recibir mercadería',
            subtitle: 'Escanea lo que llegó',
            trailing: IconButton(
              tooltip: 'Cerrar',
              color: Colors.white,
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                CampoCodigo(
                  control: _codigo,
                  foco: _foco,
                  etiqueta: 'Escanea o escribe el código',
                  alLeer: _leer,
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _elegirSinCodigo,
                  icon: const Icon(Icons.search),
                  label: const Text('Agregar producto sin código'),
                ),
                const SizedBox(height: 12),
                if (_lineas.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Text(
                      'Todavía no hay nada. Escanea el primer producto.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                for (final linea in _lineas)
                  Padding(
                    key: ValueKey(
                      '${linea.productoId}-${linea.presentacion.id}',
                    ),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _TarjetaLinea(
                      producto: _catalogo.producto(linea.productoId),
                      linea: linea,
                      onCambio: (nueva) => setState(() {
                        _lineas = [
                          for (final l in _lineas)
                            l.es(nueva.productoId, nueva.presentacion)
                                ? nueva
                                : l,
                        ];
                        _error = null;
                      }),
                      onQuitar: () => setState(() {
                        _lineas = _lineas.where((l) => l != linea).toList();
                        _error = null;
                      }),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      // Como barra inferior, los avisos flotan encima y no tapan el botón.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Total de la compra',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  Text(
                    formatMoney(_total),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _lineas.isEmpty ? null : _confirmar,
                child: const Text('Confirmar compra'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Un renglón de lo que llega: cuántos y a cuánto cada uno.
class _TarjetaLinea extends StatefulWidget {
  final Producto producto;
  final LineaCompra linea;
  final ValueChanged<LineaCompra> onCambio;
  final VoidCallback onQuitar;

  const _TarjetaLinea({
    required this.producto,
    required this.linea,
    required this.onCambio,
    required this.onQuitar,
  });

  @override
  State<_TarjetaLinea> createState() => _TarjetaLineaState();
}

class _TarjetaLineaState extends State<_TarjetaLinea> {
  late final _cantidad = TextEditingController(
    text: textoCantidad(widget.linea.cantidad),
  );
  late final _costo = TextEditingController(
    text: widget.linea.costoUnitario > 0
        ? widget.linea.costoUnitario.toStringAsFixed(2)
        : '',
  );

  @override
  void didUpdateWidget(_TarjetaLinea anterior) {
    super.didUpdateWidget(anterior);
    // La cantidad también cambia al escanear otra vez o con los botones.
    final cantidad = widget.linea.cantidad;
    if ((leerNumero(_cantidad.text) ?? 0) != cantidad) {
      _cantidad.text = textoCantidad(cantidad);
    }
  }

  @override
  void dispose() {
    _cantidad.dispose();
    _costo.dispose();
    super.dispose();
  }

  void _sumar(double paso) {
    final nueva = widget.linea.cantidad + paso;
    if (nueva > 0) widget.onCambio(widget.linea.copyWith(cantidad: nueva));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final linea = widget.linea;
    final id = '${linea.productoId}-${linea.presentacion.id}';

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.producto.nombre,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      linea.presentacion.nombre,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Quitar ${widget.producto.nombre}',
                onPressed: widget.onQuitar,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              IconButton.filledTonal(
                tooltip: 'Uno menos',
                onPressed: linea.cantidad > 1 ? () => _sumar(-1) : null,
                icon: const Icon(Icons.remove),
              ),
              SizedBox(
                width: 68,
                child: TextField(
                  key: Key('recepcion-cantidad-$id'),
                  controller: _cantidad,
                  textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                  onChanged: (texto) => widget.onCambio(
                    linea.copyWith(cantidad: leerNumero(texto) ?? 0),
                  ),
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Uno más',
                onPressed: () => _sumar(1),
                icon: const Icon(Icons.add),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: Key('recepcion-costo-$id'),
                  controller: _costo,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Costo c/u',
                    prefixText: 'S/ ',
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                  onChanged: (texto) => widget.onCambio(
                    linea.copyWith(costoUnitario: leerNumero(texto) ?? 0),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Subtotal ${formatMoney(linea.total)}',
            textAlign: TextAlign.end,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
