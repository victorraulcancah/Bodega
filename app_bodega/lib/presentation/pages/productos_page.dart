import 'package:flutter/material.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/producto.dart';
import '../../domain/logic/reglas_inventario.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';
import '../utils/barcode_scanner.dart';
import '../widgets/codigo_nuevo.dart';
import 'producto_detalle_page.dart';
import 'producto_form_page.dart';

/// La lista de productos con su stock, y la entrada para crear uno nuevo.
class ProductosPage extends StatefulWidget {
  final AppModulo modulo;
  final CatalogoRepository catalogo;

  /// Empieza una venta con el producto de ese id.
  final ValueChanged<int> onVender;

  const ProductosPage({
    super.key,
    required this.modulo,
    required this.catalogo,
    required this.onVender,
  });

  @override
  State<ProductosPage> createState() => _ProductosPageState();
}

class _ProductosPageState extends State<ProductosPage> {
  String _busqueda = '';

  void _abrir(Widget pagina) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => pagina));

  void _nuevo() => _abrir(ProductoFormPage(catalogo: widget.catalogo));

  void _ver(Producto producto) => _abrir(
    ProductoDetallePage(
      catalogo: widget.catalogo,
      productoId: producto.id,
      onVender: () => widget.onVender(producto.id),
    ),
  );

  /// Abre el producto del código leído; si nadie lo tiene, ofrece registrarlo.
  Future<void> _escanear() async {
    final codigo = await BarcodeScanner.scan(context);
    if (codigo == null || !mounted) return;

    final hallazgo =
        widget.catalogo.buscarPorCodigo(codigo) ??
        await registrarCodigoNuevo(
          context,
          catalogo: widget.catalogo,
          codigo: codigo,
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

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Column(
          children: [
            AppPageHeader(
              icon: widget.modulo.iconoActivo,
              title: widget.modulo.titulo,
              subtitle: 'Demostración: se reinicia al cerrar la app',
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
                builder: (context, _) {
                  final productos = widget.catalogo.productos
                      .where(_coincide)
                      .toList();

                  if (productos.isEmpty) {
                    return const AppEmptyState(
                      icon: Icons.search_off,
                      title: 'Sin resultados',
                      message: 'Prueba con otro nombre.',
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
                    itemCount: productos.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) => _TarjetaProducto(
                      producto: productos[i],
                      onTap: () => _ver(productos[i]),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        BotonAcciones(
          modulo: widget.modulo,
          construidas: {'Nuevo producto': _nuevo, 'Escanear código': _escanear},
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
    final principal = venta.isEmpty ? null : venta.first;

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
