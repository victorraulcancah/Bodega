import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/paginas.dart';
import '../../core/utils/format.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/repositories/compras_repository.dart';
import '../../domain/repositories/medios_pago_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';
import '../widgets/aviso.dart';
import '../widgets/compra_hojas.dart';
import '../widgets/dialogos.dart';
import '../widgets/fila_movimiento.dart';
import '../widgets/filtros.dart';
import '../widgets/paginas.dart';
import '../widgets/periodo.dart';

final _fecha = DateFormat('dd/MM/yyyy · HH:mm');

/// Las compras hechas, con su detalle y su anulación.
class ComprasPage extends StatefulWidget {
  final AppModulo modulo;
  final ComprasRepository compras;
  final MediosPagoRepository medios;
  final bool puedeAnular;

  /// Se llama cuando entró dinero a la caja.
  final VoidCallback? onMoverCaja;

  /// Abre la recepción de mercadería; null: no puede comprar.
  final void Function({bool escanear})? onRecibir;

  /// null: no puede crear proveedores.
  final VoidCallback? onNuevoProveedor;

  const ComprasPage({
    super.key,
    required this.modulo,
    required this.compras,
    required this.medios,
    required this.puedeAnular,
    this.onMoverCaja,
    this.onRecibir,
    this.onNuevoProveedor,
  });

  @override
  State<ComprasPage> createState() => _ComprasPageState();
}

class _ComprasPageState extends State<ComprasPage> {
  Periodo _periodo = Periodo.semana;
  String _busqueda = '';

  /// Cambia para volver a pedir la lista.
  int _version = 0;

  Future<void> _filtrar() async {
    final nuevo = await pedirFiltros<Periodo>(
      context,
      actual: _periodo,
      vacio: Periodo.semana,
      campos: (valor, cambiar) => [
        FiltroOpciones<Periodo>(
          etiqueta: 'Periodo',
          valor: valor,
          opciones: [for (final p in Periodo.values) (p, p.nombre)],
          onCambio: cambiar,
        ),
      ],
    );
    if (nuevo != null && mounted) setState(() => _periodo = nuevo);
  }

  /// Las de todo el periodo, no solo las que ya se bajaron.
  Future<List<Compra>> _todas() async {
    final compras = <Compra>[];
    var pagina = 1;
    List<Compra> filas;
    do {
      filas = await widget.compras.listar(
        _periodo.desde,
        _periodo.hasta,
        pagina: pagina++,
      );
      compras.addAll(filas);
    } while (filas.length >= filasPorPagina);
    return compras;
  }

  /// Cuánto se compró en el periodo; lo anulado no se suma.
  Future<void> _verResumen() async {
    final List<Compra> todas;
    try {
      todas = await _todas();
    } on ApiException catch (e) {
      if (mounted) avisar(context, e.mensaje);
      return;
    }
    if (!mounted) return;
    final vigentes = todas.where((c) => c.anulada == null).toList();
    final alCredito = vigentes.where((c) => c.deuda != null).length;

    return abrirResumen(
      context,
      titulo: 'Compras del periodo',
      tarjetas: (_) => TarjetasInfo(
        tarjetas: [
          TarjetaInfo(
            icono: Icons.shopping_cart_outlined,
            etiqueta: 'Comprado',
            valor: formatMoney(vigentes.fold<double>(0, (s, c) => s + c.total)),
            color: const Color(0xFF7C3AED),
          ),
          TarjetaInfo(
            icono: Icons.receipt_long,
            etiqueta: 'Compras',
            valor: '${vigentes.length}',
            color: const Color(0xFF0E90C7),
          ),
          TarjetaInfo(
            icono: Icons.schedule,
            etiqueta: 'Al crédito',
            valor: '$alCredito',
            color: const Color(0xFFD97706),
          ),
        ],
      ),
    );
  }

  bool _coincide(Compra compra) => (compra.proveedor ?? 'Sin proveedor')
      .toLowerCase()
      .contains(_busqueda.trim().toLowerCase());

  Future<void> _ver(Compra compra) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CompraDetallePage(
          compra: compra,
          compras: widget.compras,
          medios: widget.medios,
          puedeAnular: widget.puedeAnular,
          onMoverCaja: widget.onMoverCaja,
        ),
      ),
    );
    // Al volver pudo quedar anulada.
    if (mounted) setState(() => _version++);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final recibir = widget.onRecibir;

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
                hint: 'Buscar por proveedor',
                onChanged: (v) => setState(() => _busqueda = v),
                filtros: _periodo == Periodo.semana ? 0 : 1,
                onFiltros: _filtrar,
              ),
            ),
            Expanded(
              child: DatosPorPaginas<Compra>(
                key: ValueKey('$_periodo-$_version'),
                pedir: (pagina) => widget.compras.listar(
                  _periodo.desde,
                  _periodo.hasta,
                  pagina: pagina,
                ),
                id: (compra) => compra.id,
                todo: _busqueda.trim().isNotEmpty,
                builder: (context, todas, recargar, pie) {
                  final compras = todas.where(_coincide).toList();

                  return RefreshIndicator(
                    onRefresh: recargar,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
                      children: [
                        if (compras.isEmpty)
                          AppEmptyState(
                            icon: Icons.shopping_cart_outlined,
                            title: todas.isNotEmpty
                                ? 'Ninguna compra coincide'
                                : 'Sin compras',
                            message: todas.isNotEmpty
                                ? 'Prueba con otro proveedor.'
                                : 'No hay compras en este periodo.',
                          ),
                        for (final c in compras)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: AppCard(
                              onTap: () => _ver(c),
                              padding: EdgeInsets.zero,
                              child: ListTile(
                                title: Text(c.proveedor ?? 'Sin proveedor'),
                                subtitle: Text(
                                  [
                                    _fecha.format(c.fecha),
                                    '${c.productos} '
                                        '${c.productos == 1 ? 'producto' : 'productos'}',
                                    if (c.estado != EstadoCompra.recibida)
                                      c.estado.nombre,
                                    if ((c.dinero?.porDevolverte ?? 0) > 0)
                                      'te deben ${formatMoney(c.dinero!.porDevolverte)}',
                                    if (c.deuda != null && c.anulada == null)
                                      'al crédito',
                                  ].join(' · '),
                                  style: c.anulada == null
                                      ? null
                                      : TextStyle(
                                          color: theme.colorScheme.error,
                                        ),
                                ),
                                trailing: Text(
                                  formatMoney(c.total),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    decoration: c.anulada == null
                                        ? null
                                        : TextDecoration.lineThrough,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ?pie,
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
            'Ver resumen': _verResumen,
            if (recibir != null) ...{
              'Registrar compra': recibir,
              'Escanear producto': () => recibir(escanear: true),
            },
            'Nuevo proveedor': ?widget.onNuevoProveedor,
          },
        ),
      ],
    );
  }
}

/// Lo que llegó en una compra y, si se puede, su anulación.
class CompraDetallePage extends StatefulWidget {
  final Compra compra;
  final ComprasRepository compras;
  final MediosPagoRepository medios;
  final bool puedeAnular;
  final VoidCallback? onMoverCaja;

  const CompraDetallePage({
    super.key,
    required this.compra,
    required this.compras,
    required this.medios,
    required this.puedeAnular,
    this.onMoverCaja,
  });

  @override
  State<CompraDetallePage> createState() => _CompraDetallePageState();
}

class _CompraDetallePageState extends State<CompraDetallePage> {
  late Compra _compra = widget.compra;

  Future<void> _devolver() async {
    final nueva = await abrirDevolucion(context, widget.compras, _compra);
    if (nueva != null && mounted) setState(() => _compra = nueva);
  }

  Future<void> _reembolso() async {
    final nueva = await abrirReembolso(
      context,
      widget.compras,
      widget.medios,
      _compra,
    );
    if (nueva == null || !mounted) return;
    setState(() => _compra = nueva);
    widget.onMoverCaja?.call();
  }

  Future<void> _anular() async {
    final anulada = await pedirMotivo<Compra>(
      context,
      titulo: 'Anular compra',
      explicacion:
          'Lo comprado sale del stock y, si fue al crédito, se borra la deuda.',
      sugerencias: const ['Error al registrar', 'Se devolvió al proveedor'],
      anular: (motivo) => widget.compras.anular(_compra.id, motivo),
    );
    if (anulada != null && mounted) setState(() => _compra = anulada);
  }

  Widget _linea(LineaPorRecibir l, {bool faltan = false}) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(l.producto),
    subtitle: Text(
      faltan && l.pedido != l.cantidad
          ? '${formatQuantity(l.cantidad)} de ${formatQuantity(l.pedido)} × ${l.presentacion}'
          : '${formatQuantity(l.cantidad)} × ${l.presentacion}',
    ),
    trailing: Text(formatMoney(l.importe)),
  );

  Widget _monto(String etiqueta, double valor, {Color? color}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(etiqueta, style: TextStyle(color: color)),
        ),
        Text(
          formatMoney(valor),
          style: TextStyle(color: color, fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = _compra;
    final anulada = c.anulada;
    final deuda = c.deuda;

    return Scaffold(
      body: Column(
        children: [
          AppPageHeader(
            icon: Icons.shopping_cart,
            title: 'Compra',
            subtitle: _fecha.format(c.fecha),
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
                if (anulada != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'ANULADA · ${anulada.motivo}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              c.proveedor ?? 'Sin proveedor',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          EtiquetaEstado(c.estado),
                        ],
                      ),
                      if (c.medio != null)
                        Text(
                          'Pagada con '
                          '${c.pagos.length > 1 ? c.pagos.map((p) => '${p.medio} ${formatMoney(p.monto)}').join(' + ') : c.medio}'
                          '${c.deCaja ? ' · el efectivo salió de la caja' : ''}',
                        ),
                      if (deuda != null && anulada == null)
                        Text(
                          'Al crédito: faltan ${formatMoney(deuda.saldo)}'
                          '${deuda.vence == null ? '' : ' · vence ${DateFormat('dd/MM/yyyy').format(deuda.vence!)}'}',
                        ),
                      if (c.lineas.isNotEmpty) ...[
                        const Divider(height: 24),
                        Text('Lo que llegó', style: theme.textTheme.titleSmall),
                        for (final linea in c.lineas)
                          FilaMovimiento(movimiento: linea, conProducto: true),
                      ],
                      if (c.porRecibir != null && anulada == null) ...[
                        const Divider(height: 24),
                        Text(
                          'Falta que llegue',
                          style: theme.textTheme.titleSmall,
                        ),
                        for (final l in c.porRecibir!) _linea(l, faltan: true),
                        Text(
                          'Cuando llegue, recíbelo en Recepción de compras.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                      if (c.noLlego.isNotEmpty) ...[
                        const Divider(height: 24),
                        Text('Nunca llegó', style: theme.textTheme.titleSmall),
                        for (final l in c.noLlego) _linea(l),
                      ],
                      const Divider(height: 24),
                      Text(
                        'Total ${formatMoney(c.total)}',
                        textAlign: TextAlign.right,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                if (c.dinero case final dinero? when anulada == null) ...[
                  const SizedBox(height: 12),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('El dinero', style: theme.textTheme.titleSmall),
                        const SizedBox(height: 8),
                        _monto('Le has pagado', dinero.pagado),
                        _monto('Le debes', dinero.debe),
                        if (dinero.devuelto > 0)
                          _monto('Ya te devolvió', dinero.devuelto),
                        if (dinero.porDevolverte > 0) ...[
                          _monto(
                            'Te tiene que devolver',
                            dinero.porDevolverte,
                            color: theme.colorScheme.error,
                          ),
                          if (widget.puedeAnular) ...[
                            const SizedBox(height: 8),
                            FilledButton.icon(
                              onPressed: _reembolso,
                              icon: const Icon(Icons.payments_outlined),
                              label: const Text('Ya me devolvió la plata'),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ],
                if (widget.puedeAnular &&
                    anulada == null &&
                    c.devolvible.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _devolver,
                    icon: const Icon(Icons.assignment_return_outlined),
                    label: const Text('Devolver al proveedor'),
                  ),
                ],
                if (widget.puedeAnular &&
                    anulada == null &&
                    c.estado != EstadoCompra.incompleta &&
                    (c.dinero?.porDevolverte ?? 0) == 0 &&
                    (c.dinero?.devuelto ?? 0) == 0) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _anular,
                    icon: const Icon(Icons.block),
                    label: const Text('Anular compra'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
