import 'package:flutter/material.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/producto.dart';
import '../../domain/logic/reglas_inventario.dart';
import '../../domain/logic/venta.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../../domain/repositories/ventas_repository.dart';
import '../components/components.dart';
import '../utils/barcode_scanner.dart';
import '../widgets/barra_total.dart';
import '../widgets/campo_codigo.dart';
import '../widgets/cobro_sheet.dart';
import '../widgets/codigo_nuevo.dart';
import '../widgets/contador.dart';
import '../widgets/elegir_producto.dart';
import '../widgets/operacion_sheet.dart';
import 'nota_venta_page.dart';

/// El mostrador: se arma el carrito leyendo códigos o buscando, y se cobra.
class NuevaVentaPage extends StatefulWidget {
  final CatalogoRepository catalogo;
  final VentasRepository ventas;

  /// Pregunta apenas entra cuánto se vende de este producto.
  final int? productoInicial;

  /// Abre la cámara apenas entra.
  final bool escanearAlAbrir;

  const NuevaVentaPage({
    super.key,
    required this.catalogo,
    required this.ventas,
    this.productoInicial,
    this.escanearAlAbrir = false,
  });

  @override
  State<NuevaVentaPage> createState() => _NuevaVentaPageState();
}

class _NuevaVentaPageState extends State<NuevaVentaPage> {
  final _codigo = TextEditingController();
  final _foco = FocusNode();

  List<LineaVenta> _carrito = [];

  /// Por qué no se pudo agregar lo último.
  String? _aviso;

  CatalogoRepository get _catalogo => widget.catalogo;

  @override
  void initState() {
    super.initState();
    final inicial = widget.productoInicial;
    if (inicial != null || widget.escanearAlAbrir) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        inicial != null ? _pedir(_catalogo.producto(inicial)) : _escanear();
      });
    }
  }

  @override
  void dispose() {
    _codigo.dispose();
    _foco.dispose();
    super.dispose();
  }

  void _poner(LineaVenta linea) => setState(() {
    _carrito = agregarAlCarrito(_carrito, linea);
    _aviso = null;
  });

  /// Pregunta cuánto: suelto o en qué empaque.
  Future<void> _pedir(Producto producto) async {
    final linea = await pedirLineaVenta(context, producto: producto);
    if (linea != null && mounted) _poner(linea);
  }

  /// Un empaque entra de uno en uno; lo que se pesa pregunta cuánto.
  Future<void> _agregar(Hallazgo elegido) async {
    if (pidePeso(elegido)) return _pedir(elegido.producto);

    final (:producto, :presentacion) = elegido;
    if (!presentacion.seVende || presentacion.precioVenta <= 0) {
      setState(
        () => _aviso =
            '${producto.nombre} (${presentacion.nombre}) no tiene precio '
            'de venta.',
      );
      return;
    }

    _poner(
      LineaVenta(
        productoId: producto.id,
        presentacion: presentacion,
        cantidad: 1,
        precio: presentacion.precioVenta,
      ),
    );
  }

  Future<void> _escanear() async {
    final codigo = await BarcodeScanner.scan(context);
    if (codigo != null && mounted) await _leer(codigo);
  }

  Future<void> _leer(String codigo) async {
    _codigo.clear();
    final hallazgo =
        _catalogo.buscarPorCodigo(codigo) ??
        await registrarCodigoNuevo(
          context,
          catalogo: _catalogo,
          codigo: codigo,
        );
    if (hallazgo == null || !mounted) return;

    await _agregar(hallazgo);
    // Deja el campo listo para la siguiente lectura de la pistola.
    if (mounted) _foco.requestFocus();
  }

  Future<void> _buscar() async {
    final elegido = await elegirPresentacion(
      context,
      productos: _catalogo.productos,
      titulo: '¿Qué lleva?',
      // Las fracciones se eligen al pesar, salvo que sea lo único con precio.
      solo: (h) =>
          h.presentacion.seVende &&
          h.presentacion.precioVenta > 0 &&
          (h.presentacion.factor >= 1 ||
              presentacionSuelta(h.producto) == null),
      detalle: (h) => pidePeso(h)
          ? 'Suelto · ${formatMoney(h.presentacion.precioVenta)} por '
                '${h.producto.unidadBase.simbolo}'
          : '${h.presentacion.nombre} · '
                '${formatMoney(h.presentacion.precioVenta)}',
    );
    if (elegido != null && mounted) await _agregar(elegido);
  }

  /// Por qué el carrito no se puede cobrar tal como está.
  String? _problema() {
    if (_carrito.isEmpty) return null;
    try {
      calcularVenta(_carrito, _catalogo.producto);
      return null;
    } on ErrorInventario catch (e) {
      return e.mensaje;
    }
  }

  Future<void> _cobrar() async {
    final pago = await pedirPago(context, total: totalDe(_carrito));
    if (pago == null || !mounted) return;

    try {
      final venta = widget.ventas.cobrar(_carrito, pago);
      final catalogo = _catalogo;
      final ventas = widget.ventas;

      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => NotaVentaPage(
            venta: venta,
            otraVenta: (_) =>
                NuevaVentaPage(catalogo: catalogo, ventas: ventas),
          ),
        ),
      );
    } on ErrorInventario catch (e) {
      setState(() => _aviso = e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final problema = _problema();

    return Scaffold(
      body: Column(
        children: [
          AppPageHeader(
            icon: Icons.point_of_sale,
            title: 'Nueva venta',
            subtitle: 'Nota de venta',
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
                  onPressed: _buscar,
                  icon: const Icon(Icons.search),
                  label: const Text('Buscar producto'),
                ),
                const SizedBox(height: 12),
                if (_carrito.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Text(
                      'El carrito está vacío. Escanea o busca un producto.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                for (final (i, linea) in _carrito.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _Renglon(
                      producto: _catalogo.producto(linea.productoId),
                      linea: linea,
                      posicion: i,
                      onCantidad: (cantidad) => setState(() {
                        _carrito = [..._carrito]
                          ..[i] = linea.conCantidad(cantidad);
                        _aviso = null;
                      }),
                      onQuitar: () => setState(() {
                        _carrito = [..._carrito]..removeAt(i);
                        _aviso = null;
                      }),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BarraTotal(
        etiqueta: 'Total a cobrar',
        total: totalDe(_carrito),
        error: problema ?? _aviso,
        boton: 'Cobrar',
        onPressed:
            _carrito.isEmpty || problema != null || totalDe(_carrito) <= 0
            ? null
            : _cobrar,
      ),
    );
  }
}

/// Un producto del carrito.
class _Renglon extends StatelessWidget {
  final Producto producto;
  final LineaVenta linea;
  final int posicion;
  final ValueChanged<double> onCantidad;
  final VoidCallback onQuitar;

  const _Renglon({
    required this.producto,
    required this.linea,
    required this.posicion,
    required this.onCantidad,
    required this.onQuitar,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final importe = Text(
      formatMoney(linea.importe),
      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
    );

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
                      producto.nombre,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      linea.suelta
                          ? 'Suelto: ${describirLinea(linea, producto.unidadBase)}'
                          : '${linea.presentacion.nombre} · '
                                '${formatMoney(linea.precio)} c/u',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Quitar ${producto.nombre}',
                onPressed: onQuitar,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Row(
              children: [
                if (!linea.suelta)
                  Contador(
                    claveCampo: Key('venta-cantidad-$posicion'),
                    valor: linea.cantidad,
                    onCambio: onCantidad,
                  ),
                // Con la letra grande del teléfono se achica en vez de salirse.
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: importe,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
