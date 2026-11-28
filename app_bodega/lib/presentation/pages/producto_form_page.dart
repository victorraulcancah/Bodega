import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../domain/entities/producto.dart';
import '../../domain/logic/medidas.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../components/components.dart';
import '../widgets/aviso.dart';
import '../widgets/boton_enviar.dart';
import '../widgets/campo_codigo.dart';
import '../widgets/numeros.dart';
import '../widgets/presentacion_sheet.dart';

class ProductoFormPage extends StatefulWidget {
  final CatalogoRepository catalogo;

  /// Código recién escaneado con el que se está creando el producto.
  final String? codigoInicial;

  const ProductoFormPage({
    super.key,
    required this.catalogo,
    this.codigoInicial,
  });

  @override
  State<ProductoFormPage> createState() => _ProductoFormPageState();
}

class _ProductoFormPageState extends State<ProductoFormPage> {
  final _nombre = TextEditingController();
  final _precioBase = TextEditingController();

  /// El código de barras de la unidad base; el de cada empaque va con él.
  late final _codigo = TextEditingController(text: widget.codigoInicial);

  /// Precios propios de ¼ y ½ (opcionales), solo para lo que se pesa o mide.
  final _precioCuarto = TextEditingController();
  final _precioMedio = TextEditingController();
  String? _marca;
  String? _submarca;
  String? _categoria;
  String? _subcategoria;
  UnidadBase _unidad = UnidadBase.unidad;

  /// Si llegó con un código escaneado, lo normal es que así se compre.
  late bool _compraSuelto = widget.codigoInicial != null;
  List<Presentacion> _empaques = [];

  CatalogoRepository get _catalogo => widget.catalogo;

  @override
  void dispose() {
    _nombre.dispose();
    _codigo.dispose();
    _precioBase.dispose();
    _precioCuarto.dispose();
    _precioMedio.dispose();
    super.dispose();
  }

  Clasificacion? _buscar(List<Clasificacion> lista, String? nombre) {
    for (final c in lista) {
      if (c.nombre == nombre) return c;
    }
    return null;
  }

  List<String> _nombres(List<Clasificacion> lista) => [
    for (final c in lista) c.nombre,
  ];

  List<String> _hijas(List<Clasificacion> lista, String? padre) =>
      _nombres(_buscar(lista, padre)?.hijas ?? const []);

  /// Crea una marca o categoría en el servidor y la deja elegida.
  Future<void> _agregar(
    TipoClasificacion tipo,
    String nombre, {
    String? padre,
  }) async {
    final lista = tipo == TipoClasificacion.marca
        ? _catalogo.marcas
        : _catalogo.categorias;
    try {
      final nueva = await _catalogo.crearClasificacion(
        tipo,
        nombre,
        padreId: _buscar(lista, padre)?.id,
      );
      if (!mounted) return;
      setState(() {
        // El servidor devuelve la que ya existía si el nombre se repite.
        switch ((tipo, padre)) {
          case (TipoClasificacion.categoria, null):
            _categoria = nueva.nombre;
            _subcategoria = null;
          case (TipoClasificacion.categoria, _):
            _subcategoria = nueva.nombre;
          case (TipoClasificacion.marca, null):
            _marca = nueva.nombre;
            _submarca = null;
          case (TipoClasificacion.marca, _):
            _submarca = nueva.nombre;
        }
      });
    } on ApiException catch (e) {
      if (mounted) avisar(context, e.mensaje);
    }
  }

  void _cambiarUnidad(UnidadBase unidad) => setState(() {
    // Un saco de 50 kg no significa nada si ahora se cuenta en unidades.
    if (unidad != _unidad) {
      _empaques = [];
      _precioCuarto.clear();
      _precioMedio.clear();
    }
    _unidad = unidad;
  });

  /// Los precios de ¼ y ½ se guardan como presentaciones menores que 1.
  List<Presentacion> _fraccionesConPrecio() {
    if (!_unidad.fraccionable) return const [];

    return [
      for (final (id, nombre, factor, control) in [
        (901, '¼', 0.25, _precioCuarto),
        (902, '½', 0.5, _precioMedio),
      ])
        if ((leerNumero(control.text) ?? 0) > 0)
          Presentacion(
            id: id,
            nombre: '$nombre ${_unidad.simbolo}',
            factor: factor,
            precioVenta: leerNumero(control.text)!,
          ),
    ];
  }

  Future<void> _agregarEmpaque() async {
    final id = _empaques.fold(1, (mayor, p) => p.id > mayor ? p.id : mayor) + 1;
    final nuevo = await pedirPresentacion(context, unidad: _unidad, id: id);
    if (nuevo != null) setState(() => _empaques = [..._empaques, nuevo]);
  }

  Future<void> _guardar() async {
    final categorias = _catalogo.categorias;
    final categoria = _buscar(categorias, _categoria);
    final marca = _buscar(_catalogo.marcas, _marca);
    final nombre = _nombre.text.trim();

    if (nombre.isEmpty) {
      throw const ApiException('Escribe el nombre del producto.');
    }
    if (categoria == null) throw const ApiException('Elige la categoría.');

    final precio = leerNumero(_precioBase.text) ?? 0;
    final codigo = _codigo.text.trim();

    final nuevo = await _catalogo.crear(
      NuevoProducto(
        nombre: nombre,
        categoriaId: categoria.id,
        subcategoriaId: _buscar(categoria.hijas, _subcategoria)?.id,
        marcaId: marca?.id,
        submarcaId: _buscar(marca?.hijas ?? const [], _submarca)?.id,
        unidadBase: _unidad,
        presentaciones: [
          Presentacion(
            id: 1,
            nombre: _unidad.nombre,
            factor: 1,
            codigoSunat: _unidad.codigoSunat,
            seCompra: _compraSuelto,
            seVende: precio > 0,
            precioVenta: precio,
            codigoBarras: codigo.isEmpty ? null : codigo,
          ),
          ..._fraccionesConPrecio(),
          ..._empaques,
        ],
      ),
    );
    if (!mounted) return;
    avisar(context, '${nuevo.nombre} guardado.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unidad = _unidad.nombre.toLowerCase();

    Widget titulo(String texto) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        texto,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w800,
        ),
      ),
    );

    return Scaffold(
      body: Column(
        children: [
          AppPageHeader(
            icon: Icons.add_box,
            title: 'Nuevo producto',
            trailing: IconButton(
              tooltip: 'Cerrar',
              color: Colors.white,
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: _catalogo,
              builder: (context, _) => SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          titulo('1. Datos'),
                          TextField(
                            key: const Key('producto-nombre'),
                            controller: _nombre,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: const InputDecoration(
                              labelText: 'Nombre del producto',
                            ),
                          ),
                          const SizedBox(height: 12),
                          CampoCodigo(
                            control: _codigo,
                            etiqueta: 'Código de barras (opcional)',
                            ayuda:
                                'Si es de la caja o el fardo, ponlo en esa '
                                'presentación.',
                          ),
                          const SizedBox(height: 12),
                          AppCampoSeleccion(
                            etiqueta: 'Categoría',
                            opciones: _nombres(_catalogo.categorias),
                            valor: _categoria,
                            onChanged: (v) => setState(() {
                              _categoria = v;
                              _subcategoria = null;
                            }),
                            alAgregar: (nombre) =>
                                _agregar(TipoClasificacion.categoria, nombre),
                          ),
                          const SizedBox(height: 12),
                          AppCampoSeleccion(
                            etiqueta: 'Subcategoría',
                            opciones: _hijas(_catalogo.categorias, _categoria),
                            valor: _subcategoria,
                            ayuda: _categoria == null
                                ? 'Elige primero la categoría'
                                : null,
                            onChanged: (v) => setState(() => _subcategoria = v),
                            alAgregar: _categoria == null
                                ? null
                                : (nombre) => _agregar(
                                    TipoClasificacion.categoria,
                                    nombre,
                                    padre: _categoria,
                                  ),
                          ),
                          const SizedBox(height: 12),
                          AppCampoSeleccion(
                            etiqueta: 'Marca',
                            opciones: _nombres(_catalogo.marcas),
                            valor: _marca,
                            onChanged: (v) => setState(() {
                              _marca = v;
                              _submarca = null;
                            }),
                            alAgregar: (nombre) =>
                                _agregar(TipoClasificacion.marca, nombre),
                          ),
                          const SizedBox(height: 12),
                          AppCampoSeleccion(
                            etiqueta: 'Submarca',
                            opciones: _hijas(_catalogo.marcas, _marca),
                            valor: _submarca,
                            ayuda: _marca == null
                                ? 'Elige primero la marca'
                                : null,
                            onChanged: (v) => setState(() => _submarca = v),
                            alAgregar: _marca == null
                                ? null
                                : (nombre) => _agregar(
                                    TipoClasificacion.marca,
                                    nombre,
                                    padre: _marca,
                                  ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          titulo('2. ¿En qué cuentas el stock?'),
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final u in UnidadBase.values)
                                ChoiceChip(
                                  label: Text(u.nombre),
                                  selected: _unidad == u,
                                  onSelected: (_) => _cambiarUnidad(u),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'La medida más pequeña que vendes. Un saco o una caja se agregan abajo.',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('producto-precio'),
                            controller: _precioBase,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: 'Precio de venta por $unidad',
                              prefixText: 'S/ ',
                              helperText: 'Déjalo vacío si no lo vendes suelto',
                            ),
                          ),
                          if (_unidad.fraccionable) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                for (final (clave, texto, control) in [
                                  ('producto-cuarto', '¼', _precioCuarto),
                                  ('producto-medio', '½', _precioMedio),
                                ]) ...[
                                  if (control == _precioMedio)
                                    const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      key: Key(clave),
                                      controller: control,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      decoration: InputDecoration(
                                        labelText:
                                            'Precio $texto ${_unidad.simbolo}',
                                        prefixText: 'S/ ',
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Opcional. Sin precio propio, la fracción se cobra proporcional.',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text('También lo compro por $unidad'),
                            value: _compraSuelto,
                            onChanged: (v) =>
                                setState(() => _compraSuelto = v!),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          titulo('3. Presentaciones'),
                          if (_empaques.isEmpty)
                            Text(
                              'Sacos, cajas, fardos o paquetes en los que compras o vendes.',
                              style: theme.textTheme.bodySmall,
                            ),
                          for (final p in _empaques)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(p.nombre),
                              subtitle: Text(
                                [
                                  '= ${textoCantidad(p.factor)} ${_unidad.simbolo}',
                                  if (p.seCompra) 'compra',
                                  if (p.seVende)
                                    'venta ${formatMoney(p.precioVenta)}',
                                  if (p.codigoBarras != null)
                                    'cód. ${p.codigoBarras}',
                                ].join(' · '),
                              ),
                              trailing: IconButton(
                                tooltip: 'Quitar ${p.nombre}',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => setState(
                                  () => _empaques = _empaques
                                      .where((e) => e != p)
                                      .toList(),
                                ),
                              ),
                            ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: _agregarEmpaque,
                            icon: const Icon(Icons.add),
                            label: const Text('Agregar presentación'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    SafeArea(
                      top: false,
                      child: BotonEnviar(
                        texto: 'Guardar producto',
                        enviar: _guardar,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
