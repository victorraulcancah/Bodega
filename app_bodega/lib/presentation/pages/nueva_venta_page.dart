import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../core/utils/referencia.dart';
import '../../domain/entities/cotizacion.dart';
import '../../domain/entities/facturacion.dart';
import '../../domain/entities/lineas.dart';
import '../../domain/entities/producto.dart';
import '../../domain/entities/venta.dart';
import '../../domain/logic/carrito.dart';
import '../../domain/logic/medidas.dart';
import '../../domain/repositories/caja_repository.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../../domain/repositories/contactos_repository.dart';
import '../../domain/repositories/facturacion_repository.dart';
import '../../domain/repositories/medios_pago_repository.dart';
import '../../domain/repositories/ventas_repository.dart';
import '../components/components.dart';
import '../state/cotizador.dart';
import '../utils/barcode_scanner.dart';
import '../widgets/barra_total.dart';
import '../widgets/campo_codigo.dart';
import '../widgets/cobro_sheet.dart';
import '../widgets/codigo_nuevo.dart';
import '../widgets/contador.dart';
import '../widgets/opciones_carga.dart';
import '../widgets/operacion_sheet.dart';
import 'buscar_productos_page.dart';
import 'nota_venta_page.dart';

/// El mostrador: se arma el carrito leyendo códigos o buscando, y se cobra. El
/// total y el stock los confirma el servidor.
class NuevaVentaPage extends StatefulWidget {
  final CatalogoRepository catalogo;
  final VentasRepository ventas;
  final MediosPagoRepository medios;

  /// Para avisar si está cerrada; null si el rol no la ve.
  final CajaRepository? caja;

  /// null: el rol no ve comprobantes.
  final FacturacionRepository? facturacion;
  final bool puedeEmitir;

  /// Con qué comprobante empieza el cobro; null: nota de venta.
  final TipoComprobante? comprobante;

  /// Para elegir al cliente al cobrar.
  final ContactosRepository? contactos;
  final bool puedeCrearCliente;
  final bool puedeAnular;

  /// Si puede registrar un código desconocido.
  final bool puedeCrear;

  /// Si puede cobrar un precio distinto al de lista.
  final bool puedeRebajar;

  /// Pregunta apenas entra cuánto se vende de este producto.
  final int? productoInicial;

  /// Abre la cámara apenas entra.
  final bool escanearAlAbrir;

  const NuevaVentaPage({
    super.key,
    required this.catalogo,
    required this.ventas,
    required this.medios,
    this.caja,
    this.facturacion,
    this.puedeEmitir = false,
    this.comprobante,
    this.contactos,
    this.puedeCrearCliente = false,
    this.puedeAnular = false,
    this.puedeCrear = false,
    this.puedeRebajar = false,
    this.productoInicial,
    this.escanearAlAbrir = false,
  });

  @override
  State<NuevaVentaPage> createState() => _NuevaVentaPageState();
}

class _NuevaVentaPageState extends State<NuevaVentaPage> {
  final _codigo = TextEditingController();
  final _foco = FocusNode();
  final _cotizador = Cotizador();
  List<LineaVenta> _carrito = [];

  /// Por qué no se pudo agregar o cobrar.
  String? _aviso;
  bool _cobrando = false;

  /// Para no cobrar dos veces el mismo carrito al reintentar.
  String _referencia = nuevaReferencia();

  /// Lo escrito al cobrar, por si hay que corregirlo.
  Pago? _ultimoPago;

  CatalogoRepository get _catalogo => widget.catalogo;

  @override
  void initState() {
    super.initState();
    _cotizador.addListener(_repintar);
    final inicial = widget.productoInicial;
    if (inicial != null || widget.escanearAlAbrir) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final producto = inicial == null ? null : _catalogo.producto(inicial);
        producto != null ? _pedir(producto) : _escanear();
      });
    }
  }

  void _repintar() => setState(() {});

  @override
  void dispose() {
    _cotizador.dispose();
    _codigo.dispose();
    _foco.dispose();
    super.dispose();
  }

  /// Cada cambio del carrito se vuelve a consultar.
  void _cambiarCarrito(List<LineaVenta> carrito) {
    setState(() {
      _carrito = carrito;
      _aviso = null;
      _referencia = nuevaReferencia();
    });

    // Lo suelto puede venir sin pesar: entonces cuenta lo que se pidió.
    final valido =
        carrito.isNotEmpty &&
        carrito.every((l) => (l.suelto?.valor ?? l.cantidad) > 0);
    if (carrito.isNotEmpty && !valido) {
      _cotizador.fallar('Escribe una cantidad mayor que cero.');
    } else {
      _cotizador.pedir(valido ? () => widget.ventas.cotizar(carrito) : null);
    }
  }

  void _poner(LineaVenta linea) =>
      _cambiarCarrito(agregarAlCarrito(_carrito, linea));

  /// Pregunta cuánto: suelto o en qué empaque.
  Future<void> _pedir(Producto producto) async {
    final linea = await pedirLineaVenta(
      context,
      ventas: widget.ventas,
      producto: producto,
      puedeRebajar: widget.puedeRebajar,
    );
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
      LineaVenta(producto: producto, presentacion: presentacion, cantidad: 1),
    );
  }

  Future<void> _escanear() async {
    final codigo = await BarcodeScanner.scan(context);
    if (codigo != null && mounted) await _leer(codigo);
  }

  Future<void> _leer(String codigo) async {
    _codigo.clear();
    final hallazgo = await resolverCodigo(
      context,
      catalogo: _catalogo,
      codigo: codigo,
      puedeCrear: widget.puedeCrear,
    );
    if (hallazgo == null || !mounted) return;

    await _agregar(hallazgo);
    // Deja el campo listo para la siguiente lectura de la pistola.
    if (mounted) _foco.requestFocus();
  }

  /// El buscador agrega varios productos de una sola vez.
  Future<void> _buscar() async {
    final elegidos = await buscarProductos(
      context,
      titulo: '¿Qué lleva?',
      productos: _catalogo.productos,
      opciones: opcionesDeVenta,
    );
    if (elegidos == null || !mounted) return;

    var carrito = _carrito;
    for (final (:producto, :opcion, :cantidad) in elegidos) {
      final modo = opcion.suelto;
      carrito = agregarAlCarrito(
        carrito,
        modo == null
            ? LineaVenta(
                producto: producto,
                presentacion: opcion.presentacion,
                cantidad: cantidad,
              )
            // Cuánto sale y cuánto cuesta lo dice el servidor.
            : LineaVenta.suelta(
                producto: producto,
                presentacion: opcion.presentacion,
                cantidad: 0,
                suelto: PedidoSuelto(modo, cantidad),
                importe: 0,
              ),
      );
    }
    _cambiarCarrito(carrito);
  }

  /// Si se puede ofrecer boleta o factura; null si el rol no emite. Un fallo
  /// aquí no impide cobrar con nota de venta.
  Future<SituacionFacturacion?> _situacion() async {
    final facturacion = widget.facturacion;
    if (facturacion == null || !widget.puedeEmitir) return null;

    try {
      return await facturacion.situacion();
    } on ApiException catch (e) {
      return SituacionFacturacion(disponible: false, motivo: e.mensaje);
    }
  }

  Future<void> _cobrar(double total) async {
    setState(() {
      _cobrando = true;
      _aviso = null;
    });
    try {
      // Los medios se piden en el momento: pudieron cambiar.
      final medios = await widget.medios.listar();
      if (!mounted) return;
      if (medios.isEmpty) {
        throw const ApiException('No hay métodos de pago activos.');
      }
      final situacion = await _situacion();
      if (!mounted) return;
      // Mientras la persona cobra, no hay nada cargando.
      setState(() => _cobrando = false);
      final pago = await pedirPago(
        context,
        total: total,
        medios: medios,
        facturacion: situacion,
        comprobante: widget.comprobante,
        anterior: _ultimoPago,
        contactos: widget.contactos,
        puedeCrearCliente: widget.puedeCrearCliente,
      );
      if (pago == null || !mounted) return;
      _ultimoPago = pago;
      setState(() => _cobrando = true);
      final venta = await widget.ventas.cobrar(
        _carrito,
        pago,
        referencia: _referencia,
      );
      if (!mounted) return;

      final anterior = widget;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => NotaVentaPage(
            venta: venta,
            ventas: anterior.ventas,
            facturacion: anterior.facturacion,
            puedeEmitir: anterior.puedeEmitir,
            puedeAnular: anterior.puedeAnular,
            otraVenta: (_) => NuevaVentaPage(
              catalogo: anterior.catalogo,
              ventas: anterior.ventas,
              medios: anterior.medios,
              caja: anterior.caja,
              facturacion: anterior.facturacion,
              puedeEmitir: anterior.puedeEmitir,
              comprobante: anterior.comprobante,
              contactos: anterior.contactos,
              puedeCrearCliente: anterior.puedeCrearCliente,
              puedeAnular: anterior.puedeAnular,
              puedeCrear: anterior.puedeCrear,
              puedeRebajar: anterior.puedeRebajar,
            ),
          ),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _cobrando = false;
          _aviso = e.mensaje;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cotizacion = _cotizador.resultado;
    final total =
        cotizacion?.total ??
        _carrito.fold<double>(0, (suma, l) => suma + l.importe);

    return Scaffold(
      body: Column(
        children: [
          AppPageHeader(
            icon: Icons.point_of_sale,
            title: 'Nueva venta',
            subtitle: widget.comprobante?.nombre ?? 'Nota de venta',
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
                // Dentro de la lista: en pantallas chicas no quita espacio.
                if (widget.caja != null) _AvisoCaja(widget.caja!),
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
                  label: const Text('Buscar productos'),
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
                      linea: linea,
                      cotizada: cotizacion?.lineas.elementAtOrNull(i),
                      posicion: i,
                      onCantidad: (cantidad) => _cambiarCarrito(
                        [..._carrito]..[i] = linea.conCantidad(cantidad),
                      ),
                      onQuitar: () =>
                          _cambiarCarrito([..._carrito]..removeAt(i)),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BarraTotal(
        etiqueta: 'Total a cobrar',
        total: total,
        ocupado: _cotizador.calculando || _cobrando,
        error: _cotizador.error ?? _aviso,
        boton: _cobrando ? 'Cobrando…' : 'Cobrar',
        // Solo se cobra lo que el servidor ya revisó.
        onPressed: cotizacion == null || _cobrando
            ? null
            : () => _cobrar(cotizacion.total),
      ),
    );
  }
}

/// Recuerda abrir la caja para que lo cobrado entre en un turno.
class _AvisoCaja extends StatelessWidget {
  final CajaRepository caja;

  const _AvisoCaja(this.caja);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: caja,
    builder: (context, _) {
      if (!caja.conocida || caja.actual != null) {
        return const SizedBox.shrink();
      }
      final scheme = Theme.of(context).colorScheme;

      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Text(
          'La caja está cerrada: lo que cobres no entrará en un turno.',
          style: TextStyle(color: scheme.onErrorContainer),
        ),
      );
    },
  );
}

/// Un producto del carrito.
class _Renglon extends StatelessWidget {
  final LineaVenta linea;

  /// Lo que dice el servidor de esta línea; null mientras responde.
  final LineaCotizada? cotizada;
  final int posicion;
  final ValueChanged<double> onCantidad;
  final VoidCallback onQuitar;

  const _Renglon({
    required this.linea,
    required this.cotizada,
    required this.posicion,
    required this.onCantidad,
    required this.onQuitar,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nombre = linea.producto.nombre;
    final suelta = linea.suelto != null;
    final pesado = cotizada?.unidadesBase;
    // De lo suelto sin pesar no se sabe cuánto cuesta hasta que responda.
    final importe =
        cotizada?.importe ??
        (suelta && linea.cantidad <= 0 ? null : linea.importe);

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
                      nombre,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      suelta
                          ? 'Suelto: ${pesado == null ? describirLinea(linea) : describirMedida(linea.producto.unidadBase, pesado)}'
                          : '${linea.presentacion.nombre} · '
                                '${formatMoney(linea.precioUnitario)} c/u',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Quitar $nombre',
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
                if (!suelta)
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
                    child: Text(
                      importe == null ? 'S/ …' : formatMoney(importe),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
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
