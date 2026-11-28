import 'package:flutter/material.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/producto.dart';
import '../../domain/logic/reglas_inventario.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../components/components.dart';
import '../widgets/campo_codigo.dart';
import '../widgets/numeros.dart';
import '../widgets/presentacion_sheet.dart';

/// Un ejemplo que rellena el formulario para probar rápido.
class _Ejemplo {
  final String titulo;
  final String nombre;
  final String categoria;
  final String subcategoria;
  final UnidadBase unidad;
  final double precioBase;
  final double? precioCuarto;
  final double? precioMedio;
  final List<Presentacion> empaques;

  const _Ejemplo({
    required this.titulo,
    required this.nombre,
    required this.categoria,
    required this.subcategoria,
    required this.unidad,
    required this.precioBase,
    required this.empaques,
    this.precioCuarto,
    this.precioMedio,
  });
}

const _ejemplos = [
  _Ejemplo(
    titulo: 'Saco → kilo',
    nombre: 'Azúcar rubia a granel',
    categoria: 'Abarrotes',
    subcategoria: 'Azúcar',
    unidad: UnidadBase.kilogramo,
    precioBase: 3.8,
    precioCuarto: 1.1,
    precioMedio: 2,
    empaques: [
      Presentacion(
        id: 2,
        nombre: 'Saco 50 kg',
        factor: 50,
        codigoSunat: 'SA',
        seCompra: true,
        precioVenta: 170,
      ),
      Presentacion(
        id: 3,
        nombre: '½ quintal 23 kg',
        factor: 23,
        seCompra: true,
        precioVenta: 80,
      ),
    ],
  ),
  _Ejemplo(
    titulo: 'Empaquetado',
    nombre: 'Arroz Costeño Integral bolsa 1 kg',
    categoria: 'Abarrotes',
    subcategoria: 'Arroz',
    unidad: UnidadBase.unidad,
    precioBase: 5.5,
    empaques: [
      Presentacion(
        id: 2,
        nombre: 'Fardo x 20',
        factor: 20,
        codigoSunat: 'BE',
        seCompra: true,
        precioVenta: 100,
      ),
    ],
  ),
  _Ejemplo(
    titulo: 'Caja de galletas',
    nombre: 'Galleta Wafer vainilla',
    categoria: 'Galletas',
    subcategoria: 'Dulces',
    unidad: UnidadBase.unidad,
    precioBase: 1,
    empaques: [
      Presentacion(
        id: 2,
        nombre: 'Display x 6',
        factor: 6,
        seCompra: false,
        precioVenta: 5.5,
      ),
      Presentacion(
        id: 3,
        nombre: 'Caja x 36',
        factor: 36,
        codigoSunat: 'BX',
        seCompra: true,
        precioVenta: 31,
      ),
    ],
  ),
];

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
  String? _error;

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

  List<String> _hijas(List<Clasificacion> lista, String? padre) => [
    for (final c in lista)
      if (c.nombre == padre) ...c.hijas,
  ];

  String _opcional(double? valor) => valor == null ? '' : textoCantidad(valor);

  void _usar(_Ejemplo ejemplo) => setState(() {
    _nombre.text = ejemplo.nombre;
    _categoria = ejemplo.categoria;
    _subcategoria = ejemplo.subcategoria;
    _unidad = ejemplo.unidad;
    _precioBase.text = textoCantidad(ejemplo.precioBase);
    _precioCuarto.text = _opcional(ejemplo.precioCuarto);
    _precioMedio.text = _opcional(ejemplo.precioMedio);
    _empaques = [...ejemplo.empaques];
    _compraSuelto = widget.codigoInicial != null;
    _error = null;
  });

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

  void _guardar() {
    if (_categoria == null) {
      setState(() => _error = 'Elige la categoría.');
      return;
    }

    final precio = leerNumero(_precioBase.text) ?? 0;
    final codigo = _codigo.text.trim();

    try {
      final nuevo = _catalogo.crear(
        Producto(
          nombre: _nombre.text.trim(),
          marca: _marca,
          submarca: _submarca,
          categoria: _categoria!,
          subcategoria: _subcategoria,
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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('${nuevo.nombre} guardado.')));
      Navigator.pop(context);
    } on ErrorInventario catch (e) {
      setState(() => _error = e.mensaje);
    }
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
                    Text(
                      'Probar con un ejemplo',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final e in _ejemplos)
                          ActionChip(
                            label: Text(e.titulo),
                            onPressed: () => _usar(e),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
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
                            opciones: [
                              for (final c in _catalogo.categorias) c.nombre,
                            ],
                            valor: _categoria,
                            onChanged: (v) => setState(() {
                              _categoria = v;
                              _subcategoria = null;
                            }),
                            alAgregar: (nombre) {
                              _catalogo.agregarCategoria(nombre);
                              setState(() {
                                _categoria = nombre;
                                _subcategoria = null;
                              });
                            },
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
                                : (nombre) {
                                    _catalogo.agregarCategoria(
                                      nombre,
                                      padre: _categoria,
                                    );
                                    setState(() => _subcategoria = nombre);
                                  },
                          ),
                          const SizedBox(height: 12),
                          AppCampoSeleccion(
                            etiqueta: 'Marca',
                            opciones: [
                              for (final m in _catalogo.marcas) m.nombre,
                            ],
                            valor: _marca,
                            onChanged: (v) => setState(() {
                              _marca = v;
                              _submarca = null;
                            }),
                            alAgregar: (nombre) {
                              _catalogo.agregarMarca(nombre);
                              setState(() {
                                _marca = nombre;
                                _submarca = null;
                              });
                            },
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
                                : (nombre) {
                                    _catalogo.agregarMarca(
                                      nombre,
                                      padre: _marca,
                                    );
                                    setState(() => _submarca = nombre);
                                  },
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
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 16),
                    SafeArea(
                      top: false,
                      child: FilledButton(
                        onPressed: _guardar,
                        child: const Text('Guardar producto'),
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
