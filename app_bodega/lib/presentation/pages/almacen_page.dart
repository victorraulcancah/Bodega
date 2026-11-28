import 'package:flutter/material.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/entities/producto.dart';
import '../../domain/logic/medidas.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';
import '../utils/barcode_scanner.dart';
import '../widgets/ajuste_sheet.dart';
import '../widgets/aviso.dart';
import '../widgets/codigo_nuevo.dart';
import '../widgets/datos_remotos.dart';

/// Cuánto hay de cada cosa y cuánto vale; desde aquí se corrige el stock.
class AlmacenPage extends StatefulWidget {
  final AppModulo modulo;
  final CatalogoRepository catalogo;
  final bool puedeAjustar;

  /// Abre la recepción de mercadería; null: no puede comprar.
  final VoidCallback? onIngresar;

  const AlmacenPage({
    super.key,
    required this.modulo,
    required this.catalogo,
    required this.puedeAjustar,
    this.onIngresar,
  });

  @override
  State<AlmacenPage> createState() => _AlmacenPageState();
}

class _AlmacenPageState extends State<AlmacenPage> {
  String _busqueda = '';
  bool _soloSinStock = false;

  /// Cambia para volver a pedir el resumen.
  int _version = 0;

  CatalogoRepository get _catalogo => widget.catalogo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _catalogo.cargar());
  }

  Future<void> _ajustar(Producto producto) async {
    if (!widget.puedeAjustar) {
      return avisar(context, 'Tu rol no permite ajustar el stock.');
    }
    final guardado = await pedirAjuste(
      context,
      catalogo: _catalogo,
      producto: producto,
    );
    if (guardado && mounted) {
      setState(() => _version++);
      avisar(context, 'Stock ajustado.');
    }
  }

  Future<void> _escanear() async {
    final codigo = await BarcodeScanner.scan(context);
    if (codigo == null || !mounted) return;

    final hallazgo = await resolverCodigo(
      context,
      catalogo: _catalogo,
      codigo: codigo,
      puedeCrear: false,
    );
    if (hallazgo != null && mounted) await _ajustar(hallazgo.producto);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ingresar = widget.onIngresar;

    return Stack(
      children: [
        Column(
          children: [
            AppPageHeader(
              icon: widget.modulo.iconoActivo,
              title: widget.modulo.titulo,
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: _catalogo,
                builder: (context, _) {
                  final buscado = _busqueda.trim().toLowerCase();
                  final productos = [
                    for (final p in _catalogo.productos)
                      if ((!_soloSinStock || p.stock <= 0) &&
                          p.nombre.toLowerCase().contains(buscado))
                        p,
                  ];

                  return RefreshIndicator(
                    onRefresh: _catalogo.cargar,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
                      children: [
                        DatosRemotos<ResumenAlmacen>(
                          key: ValueKey(_version),
                          cargar: _catalogo.almacen,
                          builder: (context, resumen, _) => AppCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (resumen.valor != null) ...[
                                  const Text('Vale a costo'),
                                  Text(
                                    formatMoney(resumen.valor!),
                                    style: theme.textTheme.headlineMedium
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                ],
                                Text(
                                  '${resumen.productos} productos · '
                                  '${resumen.sinStock} sin stock',
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          onChanged: (v) => setState(() => _busqueda = v),
                          decoration: const InputDecoration(
                            hintText: 'Buscar producto',
                            prefixIcon: Icon(Icons.search),
                            contentPadding: EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FilterChip(
                            label: const Text('Solo sin stock'),
                            selected: _soloSinStock,
                            onSelected: (v) =>
                                setState(() => _soloSinStock = v),
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (productos.isEmpty)
                          const AppEmptyState(
                            icon: Icons.inventory_2_outlined,
                            title: 'Nada que mostrar',
                            message:
                                'Prueba con otro nombre o quita el filtro.',
                          ),
                        for (final p in productos)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: AppCard(
                              onTap: widget.puedeAjustar
                                  ? () => _ajustar(p)
                                  : null,
                              padding: EdgeInsets.zero,
                              child: ListTile(
                                title: Text(p.nombre),
                                subtitle: Text(
                                  describirStock(p),
                                  style: TextStyle(
                                    color: p.stock > 0
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.error,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                trailing: widget.puedeAjustar
                                    ? const Icon(Icons.tune)
                                    : null,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        BotonAcciones(
          modulo: widget.modulo,
          construidas: {
            'Escanear código': _escanear,
            'Ingresar stock': ?ingresar,
          },
        ),
      ],
    );
  }
}
