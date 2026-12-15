import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../core/utils/referencia.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/entities/lineas.dart';
import '../../domain/entities/producto.dart';
import '../../domain/logic/carrito.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../../domain/repositories/compras_repository.dart';
import '../../domain/repositories/contactos_repository.dart';
import '../components/components.dart';
import '../utils/barcode_scanner.dart';
import '../widgets/aviso.dart';
import '../widgets/barra_total.dart';
import '../widgets/campo_codigo.dart';
import '../widgets/codigo_nuevo.dart';
import '../widgets/contador.dart';
import '../widgets/elegir_contacto.dart';
import '../widgets/numeros.dart';
import '../widgets/opciones_carga.dart';
import 'buscar_productos_page.dart';

/// Recibir mercadería comprada: se lee el código de cada cosa que llega (o se
/// elige de la lista), se revisan cantidades y costos, y se confirma todo junto.
class RecepcionPage extends StatefulWidget {
  final CatalogoRepository catalogo;
  final ComprasRepository compras;

  /// Si puede registrar un código desconocido.
  final bool puedeCrear;

  /// Para elegir a quién se le compró.
  final ContactosRepository? contactos;
  final bool puedeCrearProveedor;

  /// Abre la cámara apenas entra.
  final bool escanearAlAbrir;

  const RecepcionPage({
    super.key,
    required this.catalogo,
    required this.compras,
    this.puedeCrear = false,
    this.escanearAlAbrir = false,
    this.contactos,
    this.puedeCrearProveedor = false,
  });

  @override
  State<RecepcionPage> createState() => _RecepcionPageState();
}

class _RecepcionPageState extends State<RecepcionPage> {
  final _codigo = TextEditingController();
  final _foco = FocusNode();
  List<LineaCompra> _lineas = [];
  String? _error;
  bool _guardando = false;

  /// Para no registrar dos veces lo mismo al reintentar.
  String _referencia = nuevaReferencia();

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

  Contacto? _proveedor;
  bool _credito = false;
  int _plazo = 15;

  void _cambiar(List<LineaCompra> lineas) => setState(() {
    _lineas = lineas;
    _error = null;
    _referencia = nuevaReferencia();
  });

  void _agregar(Hallazgo hallazgo) =>
      _cambiar(agregarLectura(_lineas, hallazgo));

  Future<void> _leer(String codigo) async {
    _codigo.clear();
    final hallazgo = await resolverCodigo(
      context,
      catalogo: _catalogo,
      codigo: codigo,
      puedeCrear: widget.puedeCrear,
    );
    if (hallazgo == null || !mounted) return;

    _agregar(hallazgo);
    // Deja el campo listo para la siguiente lectura de la pistola.
    _foco.requestFocus();
  }

  Future<void> _elegirSinCodigo() async {
    final elegidos = await buscarProductos(
      context,
      titulo: '¿Qué llegó?',
      productos: _catalogo.productos,
      opciones: opcionesDeCompra,
    );
    if (elegidos == null || !mounted) return;

    var lineas = _lineas;
    for (final (:producto, :opcion, :cantidad) in elegidos) {
      lineas = agregarLectura(lineas, (
        producto: producto,
        presentacion: opcion.presentacion,
      ), cantidad: cantidad);
    }
    _cambiar(lineas);
  }

  Future<void> _elegirProveedor() async {
    final elegido = await elegirContacto(
      context,
      contactos: widget.contactos!,
      tipo: TipoContacto.proveedor,
      puedeCrear: widget.puedeCrearProveedor,
    );
    if (elegido != null && mounted) _ponerProveedor(elegido);
  }

  /// Cambiar a quién o cómo se paga es otra compra para el servidor.
  void _ponerProveedor(Contacto? proveedor) => setState(() {
    _proveedor = proveedor;
    if (proveedor == null) _credito = false;
    _referencia = nuevaReferencia();
  });

  Widget _proveedorYPago() {
    final proveedor = _proveedor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _elegirProveedor,
                icon: const Icon(Icons.local_shipping_outlined),
                label: Text(proveedor?.nombre ?? 'Proveedor (opcional)'),
              ),
            ),
            if (proveedor != null)
              IconButton(
                tooltip: 'Quitar proveedor',
                onPressed: () => _ponerProveedor(null),
                icon: const Icon(Icons.close),
              ),
          ],
        ),
        if (proveedor != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Compra al crédito'),
            subtitle: const Text('Queda en cuentas por pagar'),
            value: _credito,
            onChanged: (v) => setState(() {
              _credito = v;
              _referencia = nuevaReferencia();
            }),
          ),
        if (_credito)
          Wrap(
            spacing: 8,
            children: [
              for (final dias in const [7, 15, 30])
                ChoiceChip(
                  label: Text('Pagar en $dias días'),
                  selected: _plazo == dias,
                  onSelected: (_) => setState(() {
                    _plazo = dias;
                    _referencia = nuevaReferencia();
                  }),
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _confirmar() async {
    if (_lineas.any((l) => l.cantidad <= 0 || l.costoUnitario <= 0)) {
      setState(() => _error = 'Completa la cantidad y el costo de cada uno.');
      return;
    }

    final cuantos = _lineas.length;
    final total = _total;
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final hoy = DateTime.now();
      await widget.compras.registrar(
        _lineas,
        referencia: _referencia,
        proveedorId: _proveedor?.id,
        credito: _credito,
        vence: _credito
            ? DateTime(hoy.year, hoy.month, hoy.day + _plazo)
            : null,
      );
      if (!mounted) return;
      avisar(
        context,
        'Compra registrada: $cuantos '
        '${cuantos == 1 ? 'producto' : 'productos'} por '
        '${formatMoney(total)}.',
      );
      Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = e.mensaje;
        });
      }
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
                  label: const Text('Buscar productos'),
                ),
                if (widget.contactos != null) ...[
                  const SizedBox(height: 8),
                  _proveedorYPago(),
                ],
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
                      '${linea.producto.id}-${linea.presentacion.id}',
                    ),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _TarjetaLinea(
                      linea: linea,
                      onCambio: (nueva) => _cambiar([
                        for (final l in _lineas)
                          l.es(nueva.producto, nueva.presentacion) ? nueva : l,
                      ]),
                      onQuitar: () => _cambiar([
                        for (final l in _lineas)
                          if (!l.es(linea.producto, linea.presentacion)) l,
                      ]),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BarraTotal(
        etiqueta: 'Total de la compra',
        total: _total,
        error: _error,
        ocupado: _guardando,
        boton: _guardando ? 'Guardando…' : 'Confirmar compra',
        onPressed: _lineas.isEmpty || _guardando ? null : _confirmar,
      ),
    );
  }
}

/// Un renglón de lo que llega: cuántos y a cuánto cada uno.
class _TarjetaLinea extends StatefulWidget {
  final LineaCompra linea;
  final ValueChanged<LineaCompra> onCambio;
  final VoidCallback onQuitar;

  const _TarjetaLinea({
    required this.linea,
    required this.onCambio,
    required this.onQuitar,
  });

  @override
  State<_TarjetaLinea> createState() => _TarjetaLineaState();
}

class _TarjetaLineaState extends State<_TarjetaLinea> {
  late final _costo = TextEditingController(
    text: widget.linea.costoUnitario > 0
        ? widget.linea.costoUnitario.toStringAsFixed(2)
        : '',
  );

  @override
  void dispose() {
    _costo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final linea = widget.linea;
    final id = '${linea.producto.id}-${linea.presentacion.id}';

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
                      linea.producto.nombre,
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
                tooltip: 'Quitar ${linea.producto.nombre}',
                onPressed: widget.onQuitar,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Contador(
                claveCampo: Key('recepcion-cantidad-$id'),
                valor: linea.cantidad,
                onCambio: (cantidad) =>
                    widget.onCambio(linea.copyWith(cantidad: cantidad)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: Key('recepcion-costo-$id'),
                  controller: _costo,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: soloDecimal,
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
