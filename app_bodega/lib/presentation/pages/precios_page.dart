import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../domain/entities/producto.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../widgets/aviso.dart';
import '../widgets/boton_enviar.dart';
import '../widgets/hoja_formulario.dart';
import '../widgets/numeros.dart';

/// El precio de todo lo que se vende; se cambia tocándolo.
class PreciosPage extends StatefulWidget {
  final AppModulo modulo;
  final CatalogoRepository catalogo;
  final bool puedeEditar;

  const PreciosPage({
    super.key,
    required this.modulo,
    required this.catalogo,
    required this.puedeEditar,
  });

  @override
  State<PreciosPage> createState() => _PreciosPageState();
}

class _PreciosPageState extends State<PreciosPage> {
  String _busqueda = '';

  CatalogoRepository get _catalogo => widget.catalogo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _catalogo.cargar());
  }

  Future<void> _cambiar(Producto producto, Presentacion presentacion) async {
    final listo = await abrirFormulario<bool>(
      context,
      titulo: 'Cambiar precio',
      builder: (_) => _Precio(
        catalogo: _catalogo,
        producto: producto,
        presentacion: presentacion,
      ),
    );
    if (listo == true && mounted) avisar(context, 'Precio guardado.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        AppPageHeader(
          icon: widget.modulo.iconoActivo,
          title: widget.modulo.titulo,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: TextField(
            onChanged: (v) => setState(() => _busqueda = v),
            decoration: const InputDecoration(
              hintText: 'Buscar producto o marca',
              prefixIcon: Icon(Icons.search),
              contentPadding: EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: _catalogo,
            builder: (context, _) {
              final buscado = _busqueda.trim().toLowerCase();
              final productos = [
                for (final p in _catalogo.productos)
                  if ('${p.nombre} ${p.marca ?? ''}'.toLowerCase().contains(
                    buscado,
                  ))
                    p,
              ];

              return RefreshIndicator(
                onRefresh: _catalogo.cargar,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (productos.isEmpty)
                      const AppEmptyState(
                        icon: Icons.sell_outlined,
                        title: 'Nada que mostrar',
                        message: 'Prueba con otro nombre.',
                      ),
                    for (final p in productos)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: AppCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                p.nombre,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              for (final pr in p.presentaciones)
                                if (pr.seVende)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    dense: true,
                                    title: Text(pr.nombre),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          formatMoney(pr.precioVenta),
                                          style: theme.textTheme.titleSmall,
                                        ),
                                        if (widget.puedeEditar) ...[
                                          const SizedBox(width: 8),
                                          const Icon(Icons.edit_outlined),
                                        ],
                                      ],
                                    ),
                                    onTap: widget.puedeEditar
                                        ? () => _cambiar(p, pr)
                                        : null,
                                  ),
                            ],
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
    );
  }
}

class _Precio extends StatefulWidget {
  final CatalogoRepository catalogo;
  final Producto producto;
  final Presentacion presentacion;

  const _Precio({
    required this.catalogo,
    required this.producto,
    required this.presentacion,
  });

  @override
  State<_Precio> createState() => _PrecioState();
}

class _PrecioState extends State<_Precio> {
  late final _precio = TextEditingController(
    text: widget.presentacion.precioVenta.toStringAsFixed(2),
  );

  @override
  void dispose() {
    _precio.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final precio = leerNumero(_precio.text) ?? 0;
    if (precio <= 0) throw const ApiException('Escribe el precio.');

    await widget.catalogo.cambiarPrecio(widget.presentacion.id, precio);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('${widget.producto.nombre} · ${widget.presentacion.nombre}'),
      const SizedBox(height: 12),
      TextField(
        key: const Key('precio-nuevo'),
        controller: _precio,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: soloDecimal,
        decoration: const InputDecoration(
          labelText: 'Precio de venta',
          prefixText: 'S/ ',
        ),
      ),
      const SizedBox(height: 16),
      BotonEnviar(texto: 'Guardar precio', enviar: _guardar),
    ],
  );
}
