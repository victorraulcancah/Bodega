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
import '../widgets/filtros.dart';
import '../widgets/hoja_formulario.dart';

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
    if (guardado && mounted) avisar(context, 'Stock ajustado.');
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

  Future<void> _filtrar() async {
    final nuevo = await pedirFiltros<bool>(
      context,
      actual: _soloSinStock,
      vacio: false,
      campos: (valor, cambiar) => [
        FiltroInterruptor(
          etiqueta: 'Solo sin stock',
          valor: valor,
          onCambio: cambiar,
        ),
      ],
    );
    if (nuevo != null && mounted) setState(() => _soloSinStock = nuevo);
  }

  /// Cuánto vale lo que hay, en tarjetas.
  Future<void> _verResumen() => abrirFormulario<void>(
    context,
    titulo: 'Resumen del almacén',
    builder: (_) => DatosRemotos<ResumenAlmacen>(
      cargar: _catalogo.almacen,
      builder: (context, resumen, _) => TarjetasInfo(
        tarjetas: [
          if (resumen.valor != null)
            TarjetaInfo(
              icono: Icons.payments_outlined,
              etiqueta: 'Vale a costo',
              valor: formatMoney(resumen.valor!),
              color: const Color(0xFF16A34A),
            ),
          TarjetaInfo(
            icono: Icons.inventory_2_outlined,
            etiqueta: 'Productos',
            valor: '${resumen.productos}',
            color: const Color(0xFF0E90C7),
          ),
          TarjetaInfo(
            icono: Icons.production_quantity_limits,
            etiqueta: 'Sin stock',
            valor: '${resumen.sinStock}',
            color: const Color(0xFFDC2626),
          ),
        ],
      ),
    ),
  );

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
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: BarraBusqueda(
                hint: 'Buscar producto',
                onChanged: (v) => setState(() => _busqueda = v),
                filtros: _soloSinStock ? 1 : 0,
                onFiltros: _filtrar,
              ),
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
            'Ver resumen': _verResumen,
          },
        ),
      ],
    );
  }
}
