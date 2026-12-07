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
import '../widgets/rebaja_sheet.dart';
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

  /// Si puede dar descuentos y regalar.
  final bool puedeDescontar;

  /// Pregunta apenas entra cuánto se vende de este producto.
  final int? productoInicial;

  /// Abre la cámara apenas entra.
  final bool escanearAlAbrir;

  /// Si puede corregir ventas ya cobradas.
  final bool puedeEditar;

  /// La venta que se está corrigiendo: al guardar se devuelve cómo quedó.
  final Venta? editar;

  /// Una venta anulada que se vuelve a cobrar: el carrito empieza con ella.
  final Venta? corrige;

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
    this.puedeDescontar = false,
    this.productoInicial,
    this.escanearAlAbrir = false,
    this.puedeEditar = false,
    this.editar,
    this.corrige,
  });

  /// El mismo mostrador, para otra venta o para corregir una.
  NuevaVentaPage copia({
    Venta? editar,
    Venta? corrige,
    TipoComprobante? comprobante,
  }) => NuevaVentaPage(
    catalogo: catalogo,
    ventas: ventas,
    medios: medios,
    caja: caja,
    facturacion: facturacion,
    puedeEmitir: puedeEmitir,
    comprobante: comprobante,
    contactos: contactos,
    puedeCrearCliente: puedeCrearCliente,
    puedeAnular: puedeAnular,
    puedeCrear: puedeCrear,
    puedeRebajar: puedeRebajar,
    puedeDescontar: puedeDescontar,
    puedeEditar: puedeEditar,
    editar: editar,
    corrige: corrige,
  );

  /// Cambiar una nota de venta; null: sin permiso.
  Future<Venta?> Function(BuildContext context, Venta venta)? get alEditar =>
      !puedeEditar
      ? null
      : (context, venta) => Navigator.of(
          context,
        ).push<Venta>(MaterialPageRoute(builder: (_) => copia(editar: venta)));

  /// Volver a cobrar una venta con comprobante que se acaba de anular.
  void Function(BuildContext context, Venta anulada) get alCorregir =>
      (context, anulada) => Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) =>
              copia(corrige: anulada, comprobante: anulada.comprobante?.tipo),
        ),
      );

  @override
  State<NuevaVentaPage> createState() => _NuevaVentaPageState();
}

class _NuevaVentaPageState extends State<NuevaVentaPage> {
  final _codigo = TextEditingController();
  final _foco = FocusNode();
  final _cotizador = Cotizador();
  List<LineaVenta> _carrito = [];

  /// El descuento a toda la venta, si se dio uno.
  Descuento? _descuento;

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
    if (widget.editar ?? widget.corrige case final venta?) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _empezarCon(venta));
    }
    final inicial = widget.productoInicial;
    if (inicial != null || widget.escanearAlAbrir) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final producto = inicial == null ? null : _catalogo.producto(inicial);
        producto != null ? _pedir(producto) : _escanear();
      });
    }
  }

  void _repintar() => setState(() {});

  /// Llena el carrito y el pago con los de una venta.
  void _empezarCon(Venta venta) {
    if (!mounted) return;

    final (:lineas, :faltan) = carritoDeVenta(
      venta,
      _catalogo.producto,
      conservar: widget.editar != null,
      puedeRebajar: widget.puedeRebajar,
      puedeDescontar: widget.puedeDescontar,
    );
    _ultimoPago = Pago(
      MedioPago(id: venta.medioId ?? 0, nombre: venta.medio, tipo: venta.tipo),
      recibido: venta.recibido,
      cliente: venta.cliente,
      clienteId: venta.clienteId,
    );
    _cambiarCarrito(lineas);
    if (faltan.isNotEmpty) {
      setState(() => _aviso = 'Ya no están: ${faltan.join(', ')}.');
    }
  }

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
      // Sin productos no queda nada que rebajar.
      if (carrito.isEmpty) _descuento = null;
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
      final editada = widget.editar;
      _cotizador.pedir(
        !valido
            ? null
            : editada == null
            ? () => widget.ventas.cotizar(carrito, descuento: _descuento)
            : () => widget.ventas.cotizarCambio(editada.id, carrito),
      );
    }
  }

  void _poner(LineaVenta linea) =>
      _cambiarCarrito(agregarAlCarrito(_carrito, linea));

  /// Descuento o regalo de un producto del carrito.
  Future<void> _rebajar(int i) async {
    final linea = _carrito[i];
    final cotizada = _cotizador.resultado?.lineas.elementAtOrNull(i);
    // Lo suelto sabe cuánto vale cuando el servidor lo pesa.
    final lista = linea.suelto == null
        ? linea.valorLista
        : cotizada == null
        ? null
        : cotizada.importe + cotizada.descuento;

    final rebaja = await pedirRebaja(
      context,
      titulo: 'Descuento o regalo',
      detalle: linea.producto.nombre,
      valorLista: lista,
      actual: Rebaja(descuento: linea.descuento, regalo: linea.regalo),
    );
    if (rebaja != null && mounted) {
      _cambiarCarrito([..._carrito]..[i] = linea.conRebaja(rebaja));
    }
  }

  /// Descuento a toda la venta.
  Future<void> _rebajarVenta() async {
    final rebaja = await pedirRebaja(
      context,
      titulo: 'Descuento a toda la venta',
      detalle: 'Se reparte entre los productos que se cobran.',
      conRegalo: false,
      actual: Rebaja(descuento: _descuento),
    );
    if (rebaja == null || !mounted) return;

    _descuento = rebaja.descuento;
    _cambiarCarrito(_carrito);
  }

  /// Al corregir, lo que esa venta se llevó también se puede volver a vender.
  Producto _disponible(Producto producto) {
    final suyo = (widget.editar?.lineas ?? const <Movimiento>[])
        .where((l) => l.productoId == producto.id)
        .fold<double>(0, (suma, l) => suma + l.unidadesBase);
    return suyo == 0 ? producto : producto.conStock(producto.stock + suyo);
  }

  /// La vista previa de una línea nueva al corregir: se calcula junto con lo
  /// que queda en la venta, y se muestra solo ella.
  Future<Cotizacion> _cotizarNueva(Venta venta, LineaVenta linea) async {
    final todo = await widget.ventas.cotizarCambio(venta.id, [
      ..._carrito,
      linea,
    ]);
    final ultima = todo.lineas.last;
    return Cotizacion(
      total: ultima.importe,
      ganancia: ultima.ganancia,
      lineas: [ultima],
    );
  }

  /// Pregunta cuánto: suelto o en qué empaque.
  Future<void> _pedir(Producto producto) async {
    final editada = widget.editar;
    final linea = await pedirLineaVenta(
      context,
      ventas: widget.ventas,
      producto: _disponible(producto),
      puedeRebajar: widget.puedeRebajar,
      cotizar: editada == null
          ? null
          : (linea) => _cotizarNueva(editada, linea),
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
      productos: [for (final p in _catalogo.productos) _disponible(p)],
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
      final editada = widget.editar;
      // Corregir no emite comprobantes.
      final situacion = editada == null ? await _situacion() : null;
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
        correccion: editada == null
            ? null
            : CorreccionCobro(
                efectivoAntes: editada.tipo == TipoPago.efectivo
                    ? editada.total
                    : 0,
                delTurno: _cotizador.resultado?.delTurno ?? true,
              ),
      );
      if (pago == null || !mounted) return;
      _ultimoPago = pago;
      setState(() => _cobrando = true);
      if (editada != null) {
        final corregida = await widget.ventas.editar(
          editada,
          _carrito,
          pago,
          referencia: _referencia,
        );
        if (mounted) Navigator.of(context).pop(corregida);
        return;
      }
      final venta = await widget.ventas.cobrar(
        _carrito,
        pago,
        referencia: _referencia,
        descuento: _descuento,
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
            onEditar: anterior.alEditar,
            onCorregir: anterior.alCorregir,
            otraVenta: (_) => anterior.copia(
              comprobante: anterior.corrige == null
                  ? anterior.comprobante
                  : null,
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
            title: switch ((widget.editar, widget.corrige)) {
              (final Venta v, _) => 'Corregir ${v.numero}',
              (_, final Venta _) => 'Cobrar de nuevo',
              _ => 'Nueva venta',
            },
            subtitle: switch ((widget.editar, widget.corrige)) {
              (Venta _, _) => 'Cambia los productos o el pago',
              (_, final Venta v) =>
                'Reemplaza a ${v.comprobante?.numero ?? v.numero}',
              _ => widget.comprobante?.nombre ?? 'Nota de venta',
            },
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
                if (widget.caja != null && widget.editar == null)
                  _AvisoCaja(widget.caja!),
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
                      // Lo que la venta ya tenía no se rebaja.
                      onRebaja: widget.puedeDescontar && linea.lineaId == null
                          ? () => _rebajar(i)
                          : null,
                    ),
                  ),
                if (cotizacion != null &&
                    (cotizacion.descuento > 0 || cotizacion.regalos > 0))
                  _ResumenRebajas(cotizacion),
                if (widget.puedeDescontar &&
                    widget.editar == null &&
                    _carrito.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: _rebajarVenta,
                    icon: const Icon(Icons.local_offer_outlined),
                    label: Text(
                      _descuento == null
                          ? 'Descuento a toda la venta'
                          : 'Descuento de ${_descuento!.texto} · cambiar',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BarraTotal(
        etiqueta: widget.editar == null ? 'Total a cobrar' : 'Nuevo total',
        total: total,
        ocupado: _cotizador.calculando || _cobrando,
        error: _cotizador.error ?? _aviso,
        boton: widget.editar == null
            ? (_cobrando ? 'Cobrando…' : 'Cobrar')
            : (_cobrando ? 'Guardando…' : 'Continuar'),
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

  /// Descuento o regalo; null si no se puede.
  final VoidCallback? onRebaja;

  const _Renglon({
    required this.linea,
    required this.cotizada,
    required this.posicion,
    required this.onCantidad,
    required this.onQuitar,
    this.onRebaja,
  });

  /// Lo que se rebajó o regaló de este producto, para mostrarlo.
  String? _rebaja(LineaCotizada? cotizada) {
    if (cotizada != null) {
      if (cotizada.regalo) {
        return 'Regalo · vale ${formatMoney(cotizada.descuento)}';
      }
      if (cotizada.descuento > 0) {
        return 'Descuento −${formatMoney(cotizada.descuento)}';
      }
    }
    if (linea.regalo) return 'Regalo';
    final descuento = linea.descuento;
    return descuento == null ? null : 'Descuento ${descuento.texto}';
  }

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
                    if (_rebaja(cotizada) case final texto?)
                      Text(
                        texto,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                  ],
                ),
              ),
              if (onRebaja != null)
                IconButton(
                  tooltip: 'Descuento o regalo de $nombre',
                  onPressed: onRebaja,
                  icon: Icon(
                    linea.regalo || linea.descuento != null
                        ? Icons.local_offer
                        : Icons.local_offer_outlined,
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

/// Cuánto se rebajó y cuánto se regala, junto al carrito.
class _ResumenRebajas extends StatelessWidget {
  final Cotizacion cotizacion;

  const _ResumenRebajas(this.cotizacion);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    Widget fila(String etiqueta, String valor) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(etiqueta)),
          const SizedBox(width: 8),
          Text(valor, style: theme.textTheme.titleSmall),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        child: Column(
          children: [
            fila('Sin descuentos', formatMoney(cotizacion.subtotal)),
            if (cotizacion.descuento > 0)
              fila('Descuentos', '−${formatMoney(cotizacion.descuento)}'),
            if (cotizacion.regalos > 0)
              fila('Regalos (lo que valen)', formatMoney(cotizacion.regalos)),
          ],
        ),
      ),
    );
  }
}
