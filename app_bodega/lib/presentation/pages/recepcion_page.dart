import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../core/utils/referencia.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/entities/lineas.dart';
import '../../domain/entities/producto.dart';
import '../../domain/entities/venta.dart';
import '../../domain/logic/carrito.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../../domain/repositories/compras_repository.dart';
import '../../domain/repositories/contactos_repository.dart';
import '../../domain/repositories/medios_pago_repository.dart';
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

/// Registrar una compra: se lee el código de cada cosa (o se elige de la lista),
/// se revisan cantidades y costos, se dice cómo se paga y si ya llegó.
class RecepcionPage extends StatefulWidget {
  final CatalogoRepository catalogo;
  final ComprasRepository compras;

  /// Si puede registrar un código desconocido.
  final bool puedeCrear;

  /// Para elegir a quién se le compró.
  final ContactosRepository? contactos;
  final bool puedeCrearProveedor;

  /// Con qué se puede pagar; null: no se pregunta.
  final MediosPagoRepository? medios;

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
    this.medios,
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
    _cargarMedios();
    if (widget.escanearAlAbrir) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _escanear());
    }
  }

  @override
  void dispose() {
    _codigo.dispose();
    _foco.dispose();
    for (final fila in _filas) {
      fila.monto.dispose();
    }
    super.dispose();
  }

  Future<void> _escanear() async {
    final codigo = await BarcodeScanner.scan(context);
    if (codigo != null && mounted) await _leer(codigo);
  }

  Contacto? _proveedor;
  int _plazo = 15;

  /// Con qué se paga: una fila por método. La última se lleva lo que falte.
  final List<_FilaPago> _filas = [_FilaPago()];

  List<MedioPago> _medios = const [];
  bool _deCaja = true;
  bool _llego = true;

  bool get _credito => _filas.any((f) => f.id == _idCredito);

  MedioPago? _medioDe(int? id) => _medios.where((m) => m.id == id).firstOrNull;

  bool get _conEfectivo =>
      _filas.any((f) => _medioDe(f.id)?.tipo == TipoPago.efectivo);

  /// Cuánto va en esa fila: lo escrito o, en la última, lo que falta.
  double _montoDe(int fila) {
    double escrito(_FilaPago f) => leerNumero(f.monto.text) ?? 0;
    if (fila < _filas.length - 1) return escrito(_filas[fila]);

    final otros = _filas
        .take(fila)
        .fold<double>(0, (suma, f) => suma + escrito(f));
    return ((_total - otros) * 100).round() / 100;
  }

  Future<void> _cargarMedios() async {
    final repositorio = widget.medios;
    if (repositorio == null) return;

    try {
      final medios = await repositorio.listar();
      if (!mounted) return;
      setState(
        () => _medios = [
          for (final m in medios)
            if (m.tipo != TipoPago.credito) m,
        ],
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  /// Cualquier cambio en cómo se guarda es otra compra para el servidor.
  void _elegir(VoidCallback cambio) => setState(() {
    cambio();
    _error = null;
    _referencia = nuevaReferencia();
  });

  void _quitarFila(_FilaPago fila) {
    _elegir(() => _filas.remove(fila));
    // Su campo sigue en pantalla hasta que se vuelva a dibujar.
    WidgetsBinding.instance.addPostFrameCallback((_) => fila.monto.dispose());
  }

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

  void _ponerProveedor(Contacto? proveedor) => _elegir(() {
    _proveedor = proveedor;
    if (proveedor != null) return;
    for (final fila in _filas) {
      if (fila.id == _idCredito) fila.id = null;
    }
  });

  Widget _filaDePago(int i) {
    final fila = _filas[i];
    final varias = _filas.length > 1;
    final ocupados = {
      for (final f in _filas)
        if (f != fila) f.id,
    };

    DropdownMenuItem<int> opcion(int id, IconData icono, String nombre) =>
        DropdownMenuItem(
          value: id,
          child: Row(
            children: [
              // Con el monto al lado no hay sitio para el ícono.
              if (!varias) ...[Icon(icono, size: 20), const SizedBox(width: 8)],
              Flexible(child: Text(nombre, overflow: TextOverflow.ellipsis)),
            ],
          ),
        );

    final selector = InputDecorator(
      decoration: const InputDecoration(
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          key: Key('pago-medio-$i'),
          isExpanded: true,
          value: fila.id,
          hint: const Text('Elige'),
          items: [
            for (final m in _medios)
              if (!ocupados.contains(m.id))
                opcion(
                  m.id,
                  m.tipo == TipoPago.efectivo
                      ? Icons.payments_outlined
                      : Icons.phone_iphone,
                  m.nombre,
                ),
            if (widget.contactos != null && !ocupados.contains(_idCredito))
              opcion(_idCredito, Icons.schedule, 'Al crédito'),
          ],
          onChanged: (id) {
            _elegir(() => fila.id = id);
            if (id == _idCredito && _proveedor == null) _elegirProveedor();
          },
        ),
      ),
    );
    if (!varias) return selector;

    final resto = _montoDe(i);
    return Padding(
      key: ObjectKey(fila),
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(flex: 6, child: selector),
          const SizedBox(width: 8),
          Expanded(
            flex: 5,
            child: i == _filas.length - 1
                ? InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Lo que falta',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 14,
                      ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formatMoney(resto < 0 ? 0 : resto),
                        key: const Key('pago-resto'),
                      ),
                    ),
                  )
                : TextField(
                    key: Key('pago-monto-$i'),
                    controller: fila.monto,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: soloDecimal,
                    decoration: const InputDecoration(
                      labelText: 'Monto',
                      prefixText: 'S/ ',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 14,
                      ),
                    ),
                    onChanged: (_) => _elegir(() {}),
                  ),
          ),
          IconButton(
            tooltip: 'Quitar este pago',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 40),
            onPressed: () => _quitarFila(fila),
            icon: const Icon(Icons.close, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _proveedorYPago() {
    final theme = Theme.of(context);
    final proveedor = _proveedor;
    final opciones = _medios.length + (widget.contactos != null ? 1 : 0);
    final debe = _filas.indexWhere((f) => f.id == _idCredito);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.contactos != null)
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
          const SizedBox(height: 12),
          Text('¿Cómo la pagas?', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          for (var i = 0; i < _filas.length; i++) _filaDePago(i),
          if (_filas.length < opciones && _filas.every((f) => f.id != null))
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _elegir(() => _filas.add(_FilaPago())),
                icon: const Icon(Icons.add),
                label: const Text('Otro método'),
              ),
            ),
          if (_conEfectivo)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('El dinero sale de la caja'),
              subtitle: Text(
                !_deCaja
                    ? 'La caja no se toca'
                    : _filas.length > 1
                    ? 'Se descuenta de la caja solo lo que es en efectivo'
                    : 'Se descuenta de la caja',
              ),
              value: _deCaja,
              onChanged: (v) => _elegir(() => _deCaja = v),
            ),
          if (debe >= 0) ...[
            const SizedBox(height: 6),
            Text(
              proveedor == null
                  ? 'Elige a qué proveedor se la vas a deber.'
                  : _filas.length == 1
                  ? 'Queda en Cuentas por pagar.'
                  : 'Le quedas debiendo '
                        '${formatMoney(_montoDe(debe) < 0 ? 0 : _montoDe(debe))}. '
                        'Queda en Cuentas por pagar.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: proveedor == null ? theme.colorScheme.error : null,
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final dias in const [7, 15, 30])
                  ChoiceChip(
                    label: Text('Pagar en $dias días'),
                    selected: _plazo == dias,
                    onSelected: (_) => _elegir(() => _plazo = dias),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Text('¿Ya llegó la mercadería?', style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Sí, ya la tengo'),
                selected: _llego,
                onSelected: (_) => _elegir(() => _llego = true),
              ),
              ChoiceChip(
                label: const Text('Todavía no'),
                selected: !_llego,
                onSelected: (_) => _elegir(() => _llego = false),
              ),
            ],
          ),
          if (!_llego)
            Text(
              'El stock sube cuando la recibas en Recepción de compras.',
              style: theme.textTheme.bodySmall,
            ),
        ],
      ),
    );
  }

  /// Lo que falta para poder guardar el pago; null: está completo.
  String? _revisarPago() {
    if (_credito && _proveedor == null) {
      return 'Para comprar al crédito elige el proveedor.';
    }
    if (_filas.length == 1) {
      return _filas.first.id == null && _medios.isNotEmpty
          ? 'Elige cómo la pagas.'
          : null;
    }
    if (_filas.any((f) => f.id == null)) return 'Elige el método en cada pago.';

    for (var i = 0; i < _filas.length - 1; i++) {
      if (_montoDe(i) <= 0) return 'Escribe cuánto pagas con cada método.';
    }
    if (_montoDe(_filas.length - 1) <= 0) {
      return 'Los montos pasan el total de la compra.';
    }
    return null;
  }

  Future<void> _confirmar() async {
    if (_lineas.any((l) => l.cantidad <= 0 || l.costoUnitario <= 0)) {
      setState(() => _error = 'Completa la cantidad y el costo de cada uno.');
      return;
    }
    final falta = _revisarPago();
    if (falta != null) {
      setState(() => _error = falta);
      return;
    }
    final varias = _filas.length > 1;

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
        medioId: varias ? null : _medioDe(_filas.first.id)?.id,
        pagos: [
          if (varias)
            for (var i = 0; i < _filas.length; i++)
              if (_filas[i].id != _idCredito)
                (medioId: _filas[i].id!, monto: _montoDe(i)),
        ],
        deCaja: _conEfectivo && _deCaja,
        porRecibir: !_llego,
      );
      if (!mounted) return;
      avisar(
        context,
        'Compra registrada: $cuantos '
        '${cuantos == 1 ? 'producto' : 'productos'} por '
        '${formatMoney(total)}.'
        '${_llego ? '' : ' Queda por recibir.'}',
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
            title: 'Nueva compra',
            subtitle: 'Escanea lo que compras',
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
                if (_lineas.isNotEmpty) _proveedorYPago(),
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

/// La opción "Al crédito" del selector: no es un método de pago.
const _idCredito = -1;

class _FilaPago {
  int? id;
  final monto = TextEditingController();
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
