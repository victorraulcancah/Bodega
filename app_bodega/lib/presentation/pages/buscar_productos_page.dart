import 'package:flutter/material.dart';

import '../../domain/entities/lineas.dart';
import '../../domain/entities/producto.dart';
import '../../domain/logic/medidas.dart';
import '../components/components.dart';
import '../utils/barcode_scanner.dart';
import '../widgets/numeros.dart';
import '../widgets/opciones_carga.dart';

/// Un producto marcado, con la unidad y la cantidad elegidas.
typedef Seleccion = ({Producto producto, OpcionCarga opcion, double cantidad});

/// Buscar productos y agregar varios de una vez: se marcan, se les pone unidad y
/// cantidad en la misma tarjeta y entran juntos. Devuelve null si se cierra.
Future<List<Seleccion>?> buscarProductos(
  BuildContext context, {
  required String titulo,
  required List<Producto> productos,
  required List<OpcionCarga> Function(Producto) opciones,
}) => Navigator.of(context).push<List<Seleccion>>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => _BuscarProductosPage(
      titulo: titulo,
      productos: productos,
      opciones: opciones,
    ),
  ),
);

/// Lo elegido en una tarjeta mientras la pantalla está abierta.
class _Marcado {
  OpcionCarga opcion;
  String cantidad;

  _Marcado(this.opcion) : cantidad = textoCantidad(opcion.inicial);
}

class _BuscarProductosPage extends StatefulWidget {
  final String titulo;
  final List<Producto> productos;
  final List<OpcionCarga> Function(Producto) opciones;

  const _BuscarProductosPage({
    required this.titulo,
    required this.productos,
    required this.opciones,
  });

  @override
  State<_BuscarProductosPage> createState() => _BuscarProductosPageState();
}

class _BuscarProductosPageState extends State<_BuscarProductosPage> {
  final _buscar = TextEditingController();
  String? _categoria;
  String? _marca;
  bool _verFiltros = false;

  /// Por id de producto. Se conserva aunque la búsqueda lo esconda.
  final Map<int, _Marcado> _marcados = {};

  /// Solo los que tienen con qué agregarse, con sus opciones.
  late final Map<Producto, List<OpcionCarga>> _ofrecidos = {
    for (final p in widget.productos)
      if (widget.opciones(p) case final opciones when opciones.isNotEmpty)
        p: opciones,
  };

  int get _filtros => (_categoria != null ? 1 : 0) + (_marca != null ? 1 : 0);

  @override
  void dispose() {
    _buscar.dispose();
    super.dispose();
  }

  bool _coincide(Producto p) {
    if (_categoria != null && p.categoria != _categoria) return false;
    if (_marca != null && p.marca != _marca) return false;

    final texto = [
      p.nombre,
      p.marca,
      p.submarca,
      p.categoria,
      p.subcategoria,
      for (final x in p.presentaciones) x.codigoBarras,
    ].whereType<String>().join(' ').toLowerCase();

    // Cada palabra por separado: "arroz extra" encuentra "Arroz Costeño Extra".
    return _buscar.text
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .every(texto.contains);
  }

  List<Seleccion> get _listos => [
    for (final entrada in _ofrecidos.entries)
      if (_marcados[entrada.key.id] case final marcado?)
        if ((leerNumero(marcado.cantidad) ?? 0) > 0)
          (
            producto: entrada.key,
            opcion: marcado.opcion,
            cantidad: leerNumero(marcado.cantidad)!,
          ),
  ];

  void _alternar(Producto producto) => setState(() {
    if (_marcados.remove(producto.id) == null) {
      _marcados[producto.id] = _Marcado(_ofrecidos[producto]!.first);
    }
  });

  Future<void> _escanear() async {
    final codigo = await BarcodeScanner.scan(context);
    if (codigo != null && mounted) setState(() => _buscar.text = codigo);
  }

  Widget _filtro(
    String etiqueta,
    String? valor,
    Iterable<String?> valores,
    ValueChanged<String?> onChanged,
  ) {
    final opciones = valores.whereType<String>().toSet().toList()..sort();

    return Expanded(
      child: DropdownButtonFormField<String?>(
        key: ValueKey('$etiqueta-$valor'),
        initialValue: valor,
        isExpanded: true,
        decoration: InputDecoration(labelText: etiqueta),
        items: [
          const DropdownMenuItem(child: Text('Todas')),
          for (final o in opciones)
            DropdownMenuItem(
              value: o,
              child: Text(o, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (v) => setState(() => onChanged(v)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final apagado = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final visibles = _ofrecidos.keys.where(_coincide).toList();
    final listos = _listos;
    final marcados = _marcados.length;

    return Scaffold(
      body: Column(
        children: [
          AppPageHeader(
            icon: Icons.manage_search,
            title: widget.titulo,
            trailing: IconButton(
              tooltip: 'Cerrar',
              color: Colors.white,
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('elegir-buscar'),
                        controller: _buscar,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Nombre, marca o código',
                          prefixIcon: const Icon(Icons.search),
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 12,
                          ),
                          suffixIcon: _buscar.text.isEmpty
                              ? IconButton(
                                  tooltip: 'Escanear con la cámara',
                                  icon: const Icon(Icons.qr_code_scanner),
                                  onPressed: _escanear,
                                )
                              : IconButton(
                                  tooltip: 'Borrar búsqueda',
                                  icon: const Icon(Icons.clear),
                                  onPressed: () => setState(_buscar.clear),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Badge(
                      isLabelVisible: _filtros > 0,
                      label: Text('$_filtros'),
                      child: IconButton.filledTonal(
                        tooltip: 'Filtros',
                        isSelected: _verFiltros,
                        onPressed: () =>
                            setState(() => _verFiltros = !_verFiltros),
                        icon: const Icon(Icons.tune),
                      ),
                    ),
                  ],
                ),
                if (_verFiltros) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _filtro(
                        'Categoría',
                        _categoria,
                        _ofrecidos.keys.map((p) => p.categoria),
                        (v) => _categoria = v,
                      ),
                      const SizedBox(width: 8),
                      _filtro(
                        'Marca',
                        _marca,
                        _ofrecidos.keys.map((p) => p.marca),
                        (v) => _marca = v,
                      ),
                    ],
                  ),
                  if (_filtros > 0)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => setState(() {
                          _categoria = null;
                          _marca = null;
                        }),
                        icon: const Icon(Icons.filter_alt_off_outlined),
                        label: const Text('Limpiar filtros'),
                      ),
                    ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${visibles.length} '
                        '${visibles.length == 1 ? 'producto' : 'productos'}',
                        style: apagado,
                      ),
                    ),
                    if (marcados > 0)
                      Text(
                        '$marcados '
                        '${marcados == 1 ? 'elegido' : 'elegidos'}',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: visibles.isEmpty
                ? const AppEmptyState(
                    icon: Icons.search_off,
                    title: 'Ningún producto coincide',
                    message: 'Prueba con otro texto o quita los filtros.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    itemCount: visibles.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final producto = visibles[i];
                      return _Tarjeta(
                        // La tarjeta conserva su campo al filtrar la lista.
                        key: ValueKey(producto.id),
                        producto: producto,
                        opciones: _ofrecidos[producto]!,
                        marcado: _marcados[producto.id],
                        onAlternar: () => _alternar(producto),
                        onCambio: () => setState(() {}),
                      );
                    },
                  ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: listos.isEmpty
                ? null
                : () => Navigator.pop(context, listos),
            icon: const Icon(Icons.add_shopping_cart),
            label: Text(
              listos.isEmpty ? 'Agregar' : 'Agregar (${listos.length})',
            ),
          ),
        ),
      ),
    );
  }
}

/// Un producto del listado y, si está marcado, su unidad y cantidad.
class _Tarjeta extends StatefulWidget {
  final Producto producto;
  final List<OpcionCarga> opciones;
  final _Marcado? marcado;
  final VoidCallback onAlternar;

  /// Cambió la unidad o la cantidad.
  final VoidCallback onCambio;

  const _Tarjeta({
    super.key,
    required this.producto,
    required this.opciones,
    required this.marcado,
    required this.onAlternar,
    required this.onCambio,
  });

  @override
  State<_Tarjeta> createState() => _TarjetaState();
}

class _TarjetaState extends State<_Tarjeta> {
  late final _cantidad = TextEditingController(text: widget.marcado?.cantidad);

  @override
  void didUpdateWidget(_Tarjeta anterior) {
    super.didUpdateWidget(anterior);
    // Al marcar o cambiar de unidad se propone otra cantidad.
    final cantidad = widget.marcado?.cantidad;
    if (cantidad != null && cantidad != _cantidad.text) {
      _cantidad.text = cantidad;
    }
  }

  @override
  void dispose() {
    _cantidad.dispose();
    super.dispose();
  }

  void _poner(String cantidad) {
    widget.marcado!.cantidad = cantidad;
    widget.onCambio();
  }

  /// Lo que hay, contado en la unidad que se está eligiendo.
  String _disponible(OpcionCarga opcion) {
    final producto = widget.producto;
    if (opcion.factor == 1) {
      return '${textoCantidad(producto.stock)} ${producto.unidadBase.simbolo}';
    }
    // Hacia abajo: 2.99 sacos no son 3.
    final hay = (producto.stock / opcion.factor * 100).floor() / 100;
    return '${textoCantidad(hay)} disp.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final producto = widget.producto;
    final marcado = widget.marcado;
    final opcion = marcado?.opcion ?? widget.opciones.first;
    final hay = producto.stock > 0;

    return AppCard(
      seleccionada: marcado != null,
      onTap: widget.onAlternar,
      padding: const EdgeInsets.fromLTRB(8, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: marcado != null,
                onChanged: (_) => widget.onAlternar(),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 4),
                    Text(
                      producto.nombre,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      [
                        producto.marca,
                        producto.categoria,
                        producto.subcategoria,
                      ].whereType<String>().join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: hay
                                ? scheme.primaryContainer
                                : scheme.errorContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            hay ? _disponible(opcion) : 'Sin stock',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: hay
                                  ? scheme.onPrimaryContainer
                                  : scheme.onErrorContainer,
                            ),
                          ),
                        ),
                        if (opcion.precio != null)
                          Text(
                            opcion.precio!,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (marcado != null) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: DropdownButtonFormField<String>(
                      key: Key('unidad-${producto.id}'),
                      initialValue: opcion.clave,
                      isExpanded: true,
                      selectedItemBuilder: (_) => [
                        for (final o in widget.opciones)
                          Text(o.nombre, overflow: TextOverflow.ellipsis),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Unidad',
                        contentPadding: EdgeInsets.fromLTRB(12, 10, 4, 10),
                      ),
                      items: [
                        for (final o in widget.opciones)
                          DropdownMenuItem(
                            value: o.clave,
                            child: Text(
                              o.enLista,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (clave) {
                        final nueva = widget.opciones.firstWhere(
                          (o) => o.clave == clave,
                        );
                        marcado.opcion = nueva;
                        _poner(textoCantidad(nueva.inicial));
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: TextField(
                      key: Key('cantidad-${producto.id}'),
                      controller: _cantidad,
                      textAlign: TextAlign.center,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      // Al tocarlo queda marcado: se escribe encima.
                      onTap: () => _cantidad.selection = TextSelection(
                        baseOffset: 0,
                        extentOffset: _cantidad.text.length,
                      ),
                      onChanged: _poner,
                      decoration: InputDecoration(
                        labelText: opcion.campo,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Los pesos que más se piden, de un toque.
            if (opcion.suelto == ModoSuelto.medida)
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 6),
                child: Wrap(
                  spacing: 6,
                  children: [
                    for (final (texto, valor) in const [
                      ('¼', 0.25),
                      ('½', 0.5),
                      ('1', 1.0),
                      ('2', 2.0),
                      ('5', 5.0),
                    ])
                      ChoiceChip(
                        label: Text('$texto ${producto.unidadBase.simbolo}'),
                        showCheckmark: false,
                        selected: leerNumero(marcado.cantidad) == valor,
                        onSelected: (_) => _poner(textoCantidad(valor)),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
