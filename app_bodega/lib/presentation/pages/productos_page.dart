import 'package:flutter/material.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/producto.dart';
import '../../domain/logic/medidas.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../../domain/repositories/compras_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';
import '../utils/barcode_scanner.dart';
import '../widgets/codigo_nuevo.dart';
import '../widgets/estado_carga.dart';
import 'clasificaciones_page.dart';
import 'producto_detalle_page.dart';
import 'producto_form_page.dart';

/// La lista de productos con su stock, y la entrada para crear uno nuevo.
class ProductosPage extends StatefulWidget {
  final AppModulo modulo;
  final CatalogoRepository catalogo;

  /// null: el rol no permite comprar.
  final ComprasRepository? compras;

  /// Si puede crear productos y asignar códigos.
  final bool puedeCrear;

  /// Empieza una venta con el producto de ese id; null: no puede vender.
  final ValueChanged<int>? onVender;

  final bool verKardex;
  final bool puedeEditar;
  final bool puedeAjustar;

  const ProductosPage({
    super.key,
    required this.modulo,
    required this.catalogo,
    required this.compras,
    required this.puedeCrear,
    required this.onVender,
    this.verKardex = false,
    this.puedeEditar = false,
    this.puedeAjustar = false,
  });

  @override
  State<ProductosPage> createState() => _ProductosPageState();
}

class _ProductosPageState extends State<ProductosPage> {
  String _busqueda = '';

  void _abrir(Widget pagina) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => pagina));

  void _nuevo() => _abrir(ProductoFormPage(catalogo: widget.catalogo));

  void _ver(Producto producto) {
    final vender = widget.onVender;
    _abrir(
      ProductoDetallePage(
        catalogo: widget.catalogo,
        compras: widget.compras,
        productoId: producto.id,
        onVender: vender == null ? null : () => vender(producto.id),
        verKardex: widget.verKardex,
        puedeEditar: widget.puedeEditar,
        puedeAjustar: widget.puedeAjustar,
      ),
    );
  }

  /// Abre el producto del código leído; si nadie lo tiene, ofrece registrarlo.
  Future<void> _escanear() async {
    final codigo = await BarcodeScanner.scan(context);
    if (codigo == null || !mounted) return;

    final hallazgo = await resolverCodigo(
      context,
      catalogo: widget.catalogo,
      codigo: codigo,
      puedeCrear: widget.puedeCrear,
    );
    if (hallazgo != null && mounted) _ver(hallazgo.producto);
  }

  bool _coincide(Producto p) {
    final texto = [
      p.nombre,
      p.marca,
      p.submarca,
      p.categoria,
      p.subcategoria,
      // Así una pistola lectora también encuentra desde el buscador.
      for (final presentacion in p.presentaciones) presentacion.codigoBarras,
    ].whereType<String>().join(' ').toLowerCase();
    return texto.contains(_busqueda.trim().toLowerCase());
  }

  Widget _lista() {
    final catalogo = widget.catalogo;

    if (catalogo.productos.isEmpty &&
        (catalogo.cargando || catalogo.error != null)) {
      return EstadoCarga(
        cargando: catalogo.cargando,
        error: catalogo.error,
        onReintentar: catalogo.cargar,
      );
    }

    final productos = catalogo.productos.where(_coincide).toList();

    return RefreshIndicator(
      onRefresh: catalogo.cargar,
      child: productos.isEmpty
          ? ListView(
              children: [
                AppEmptyState(
                  icon: Icons.search_off,
                  title: catalogo.productos.isEmpty
                      ? 'Todavía no hay productos'
                      : 'Sin resultados',
                  message: catalogo.productos.isNotEmpty
                      ? 'Prueba con otro nombre.'
                      : widget.puedeCrear
                      ? 'Crea el primero desde "Acciones".'
                      : 'Todavía no los registran.',
                ),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
              itemCount: productos.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) => _TarjetaProducto(
                producto: productos[i],
                onTap: () => _ver(productos[i]),
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
              child: TextField(
                onChanged: (texto) => setState(() => _busqueda = texto),
                decoration: const InputDecoration(
                  hintText: 'Buscar por nombre, marca o código',
                  prefixIcon: Icon(Icons.search),
                  contentPadding: EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: widget.catalogo,
                builder: (context, _) => _lista(),
              ),
            ),
          ],
        ),
        BotonAcciones(
          modulo: widget.modulo,
          construidas: {
            'Nuevo producto': _nuevo,
            'Escanear código': _escanear,
            'Categorías y marcas': () =>
                _abrir(ClasificacionesPage(catalogo: widget.catalogo)),
          },
        ),
      ],
    );
  }
}

class _TarjetaProducto extends StatelessWidget {
  final Producto producto;
  final VoidCallback onTap;

  const _TarjetaProducto({required this.producto, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final apagado = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final venta = producto.presentaciones.where(
      (p) => p.seVende && p.precioVenta > 0,
    );
    // El precio de la unidad (o del kilo); si no se vende así, el primero.
    final principal = venta.isEmpty
        ? null
        : venta.firstWhere((p) => p.esBase, orElse: () => venta.first);

    return AppPressScale(
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              producto.nombre,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              [
                producto.marca,
                producto.submarca,
                producto.categoria,
                producto.subcategoria,
              ].whereType<String>().join(' · '),
              style: apagado,
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Stock', style: apagado),
                      Text(
                        describirStock(producto),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: producto.stock > 0
                              ? scheme.primary
                              : scheme.error,
                        ),
                      ),
                    ],
                  ),
                ),
                if (principal != null) ...[
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(principal.nombre, style: apagado),
                      Text(
                        formatMoney(principal.precioVenta),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
