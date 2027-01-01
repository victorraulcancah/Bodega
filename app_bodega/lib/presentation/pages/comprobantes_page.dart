import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../core/utils/referencia.dart';
import '../../domain/entities/facturacion.dart';
import '../../domain/logic/medidas.dart';
import '../../domain/repositories/facturacion_repository.dart';
import '../../domain/repositories/ventas_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../widgets/boton_enviar.dart';
import '../widgets/datos_remotos.dart';
import '../widgets/dialogos.dart';
import '../widgets/filtros.dart';
import '../widgets/paginas.dart';
import '../widgets/hoja_formulario.dart';
import '../widgets/numeros.dart';
import '../widgets/periodo.dart';
import '../widgets/tarjeta_comprobante.dart';

final _fecha = DateFormat('dd/MM/yyyy · HH:mm');

bool _vale(EstadoSunat estado) =>
    estado == EstadoSunat.aceptado || estado == EstadoSunat.observado;

/// Todas las boletas, facturas y notas emitidas.
class ComprobantesPage extends StatefulWidget {
  final AppModulo modulo;
  final FacturacionRepository facturacion;
  final VentasRepository ventas;
  final bool puedeEmitir;

  /// Anular la venta de un comprobante.
  final bool puedeAnular;

  const ComprobantesPage({
    super.key,
    required this.modulo,
    required this.facturacion,
    required this.ventas,
    this.puedeEmitir = false,
    this.puedeAnular = false,
  });

  @override
  State<ComprobantesPage> createState() => _ComprobantesPageState();
}

class _ComprobantesPageState extends State<ComprobantesPage> {
  Periodo _periodo = Periodo.semana;
  TipoComprobante? _tipo;
  bool _soloPorEnviar = false;
  String _busqueda = '';

  /// Cambia para volver a pedir la lista.
  int _version = 0;

  Future<void> _ver(ComprobanteResumen comprobante) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            _ComprobantePage(pagina: widget, id: comprobante.datos.id),
      ),
    );
    if (mounted) setState(() => _version++);
  }

  /// Cuántos filtros están puestos: lo que no es lo de siempre.
  int get _filtros =>
      (_periodo == Periodo.semana ? 0 : 1) +
      (_tipo == null ? 0 : 1) +
      (_soloPorEnviar ? 1 : 0);

  Future<void> _filtrar() async {
    final nuevo =
        await pedirFiltros<
          ({Periodo periodo, TipoComprobante? tipo, bool porEnviar})
        >(
          context,
          actual: (periodo: _periodo, tipo: _tipo, porEnviar: _soloPorEnviar),
          vacio: (periodo: Periodo.semana, tipo: null, porEnviar: false),
          campos: (valor, cambiar) => [
            FiltroOpciones<Periodo>(
              etiqueta: 'Periodo',
              valor: valor.periodo,
              opciones: [for (final p in Periodo.values) (p, p.nombre)],
              onCambio: (p) => cambiar((
                periodo: p,
                tipo: valor.tipo,
                porEnviar: valor.porEnviar,
              )),
            ),
            FiltroOpciones<TipoComprobante?>(
              etiqueta: 'Tipo',
              valor: valor.tipo,
              opciones: [
                (null, 'Todos'),
                for (final t in TipoComprobante.values) (t, t.nombre),
              ],
              onCambio: (t) => cambiar((
                periodo: valor.periodo,
                tipo: t,
                porEnviar: valor.porEnviar,
              )),
            ),
            FiltroInterruptor(
              etiqueta: 'Solo los que faltan enviar a SUNAT',
              valor: valor.porEnviar,
              onCambio: (v) => cambiar((
                periodo: valor.periodo,
                tipo: valor.tipo,
                porEnviar: v,
              )),
            ),
          ],
        );
    if (nuevo == null || !mounted) return;

    setState(() {
      _periodo = nuevo.periodo;
      _tipo = nuevo.tipo;
      _soloPorEnviar = nuevo.porEnviar;
    });
  }

  bool _coincide(ComprobanteResumen c) =>
      (!_soloPorEnviar || c.datos.estado.sePuedeEnviar) &&
      '${c.datos.numero} ${c.cliente} ${c.documento ?? ''}'
          .toLowerCase()
          .contains(_busqueda.trim().toLowerCase());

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
          child: BarraBusqueda(
            hint: 'Buscar por número o cliente',
            onChanged: (v) => setState(() => _busqueda = v),
            filtros: _filtros,
            onFiltros: _filtrar,
          ),
        ),
        Expanded(
          child: DatosPorPaginas<ComprobanteResumen>(
            key: ValueKey('$_periodo-$_tipo-$_version'),
            pedir: (pagina) => widget.facturacion.listar(
              _periodo.desde,
              _periodo.hasta,
              tipo: _tipo,
              pagina: pagina,
            ),
            id: (comprobante) => comprobante.datos.id,
            todo: _busqueda.trim().isNotEmpty || _soloPorEnviar,
            builder: (context, todos, recargar, pie) {
              final visibles = todos.where(_coincide).toList();

              return RefreshIndicator(
                onRefresh: recargar,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (visibles.isEmpty)
                      const AppEmptyState(
                        icon: Icons.receipt_long,
                        title: 'Sin comprobantes',
                        message: 'Cambia el periodo o los filtros.',
                      ),
                    for (final c in visibles)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: AppCard(
                          onTap: () => _ver(c),
                          padding: EdgeInsets.zero,
                          child: ListTile(
                            title: Text(
                              '${c.datos.tipo.nombre} ${c.datos.numero}',
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c.cliente),
                                Text(
                                  c.datos.estado.nombre,
                                  style: TextStyle(
                                    color: _vale(c.datos.estado)
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.error,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            trailing: Text(
                              formatMoney(c.total),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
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
    );
  }
}

/// Un comprobante: sus líneas, su estado y lo que se puede hacer con él.
class _ComprobantePage extends StatefulWidget {
  final ComprobantesPage pagina;
  final int id;

  const _ComprobantePage({required this.pagina, required this.id});

  @override
  State<_ComprobantePage> createState() => _ComprobantePageState();
}

class _ComprobantePageState extends State<_ComprobantePage> {
  final _datos = GlobalKey<DatosRemotosState<ComprobanteCompleto>>();

  ComprobantesPage get _pagina => widget.pagina;

  Future<void> _recargar() async => _datos.currentState?.recargar();

  /// Anular un comprobante es anular su venta: así vuelven stock y dinero.
  Future<void> _anular(ComprobanteResumen resumen) async {
    final hecho = await pedirMotivo<bool>(
      context,
      titulo: 'Anular la venta',
      explicacion:
          'Se emite la nota de crédito de ${resumen.datos.numero}, vuelve el '
          'stock y se ajusta la caja.',
      anular: (motivo) async {
        final venta = await _pagina.ventas.detalle(resumen.ventaId!);
        await _pagina.ventas.anular(venta, motivo);
        return true;
      },
    );
    if (hecho == true) await _recargar();
  }

  Future<void> _notaDebito(ComprobanteResumen resumen) async {
    final nota = await abrirFormulario<ComprobanteCompleto>(
      context,
      titulo: 'Nota de débito',
      builder: (_) =>
          _NotaDebito(facturacion: _pagina.facturacion, comprobante: resumen),
    );
    if (nota == null || !mounted) return;

    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            _ComprobantePage(pagina: _pagina, id: nota.resumen.datos.id),
      ),
    );
  }

  Widget _contenido(ComprobanteCompleto c) {
    final theme = Theme.of(context);
    final resumen = c.resumen;
    final datos = resumen.datos;
    final nota =
        datos.tipo == TipoComprobante.notaCredito ||
        datos.tipo == TipoComprobante.notaDebito;

    Widget fila(String etiqueta, double monto, [TextStyle? estilo]) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(etiqueta, style: estilo)),
          Text(formatMoney(monto), style: estilo),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_fecha.format(resumen.fecha)),
              Text(resumen.cliente, style: theme.textTheme.titleSmall),
              if (resumen.documento != null) Text(resumen.documento!),
              if (c.afecta != null) Text('Modifica ${c.afecta} · ${c.motivo}'),
              const Divider(height: 24),
              for (final l in c.lineas)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${textoCantidad(l.cantidad)} × ${l.descripcion}',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(formatMoney(l.total)),
                    ],
                  ),
                ),
              const Divider(height: 16),
              if (c.gravadas > 0) fila('Gravado', c.gravadas),
              if (c.exoneradas > 0) fila('Exonerado', c.exoneradas),
              if (c.inafectas > 0) fila('Inafecto', c.inafectas),
              fila('IGV', c.igv),
              fila(
                'Total',
                resumen.total,
                theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TarjetaComprobante(
          comprobante: datos,
          facturacion: _pagina.facturacion,
          onReenviar: !_pagina.puedeEmitir
              ? null
              : () async {
                  await _pagina.facturacion.enviar(datos.id);
                  await _recargar();
                },
        ),
        if (!nota && _vale(datos.estado)) ...[
          if (_pagina.puedeAnular && resumen.ventaId != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _anular(resumen),
              icon: const Icon(Icons.block),
              label: const Text('Anular la venta'),
            ),
          ],
          if (_pagina.puedeEmitir) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _notaDebito(resumen),
              icon: const Icon(Icons.add_circle_outline),
              label: const Text('Nota de débito'),
            ),
          ],
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        AppPageHeader(
          icon: Icons.receipt_long,
          title: 'Comprobante',
          trailing: IconButton(
            tooltip: 'Cerrar',
            color: Colors.white,
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close),
          ),
        ),
        Expanded(
          child: DatosRemotos<ComprobanteCompleto>(
            key: _datos,
            cargar: () => _pagina.facturacion.detalle(widget.id),
            builder: (context, c, _) => SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: _contenido(c),
            ),
          ),
        ),
      ],
    ),
  );
}

class _NotaDebito extends StatefulWidget {
  final FacturacionRepository facturacion;
  final ComprobanteResumen comprobante;

  const _NotaDebito({required this.facturacion, required this.comprobante});

  @override
  State<_NotaDebito> createState() => _NotaDebitoState();
}

class _NotaDebitoState extends State<_NotaDebito> {
  final _descripcion = TextEditingController();
  final _monto = TextEditingController();

  /// Para no emitir dos veces si se reintenta.
  final _referencia = nuevaReferencia();
  Map<String, String>? _motivos;
  String? _motivo;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final motivos = await widget.facturacion.motivosDebito();
      if (mounted) setState(() => _motivos = motivos);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  @override
  void dispose() {
    _descripcion.dispose();
    _monto.dispose();
    super.dispose();
  }

  Future<void> _emitir() async {
    final monto = leerNumero(_monto.text) ?? 0;
    final descripcion = _descripcion.text.trim();
    if (descripcion.isEmpty) {
      throw const ApiException('Escribe por qué se cobra.');
    }
    if (monto <= 0) throw const ApiException('Escribe cuánto.');

    final nota = await widget.facturacion.notaDebito(
      widget.comprobante.datos.id,
      motivo: _motivo!,
      descripcion: descripcion,
      monto: monto,
      referencia: _referencia,
    );
    if (mounted) Navigator.pop(context, nota);
  }

  @override
  Widget build(BuildContext context) {
    final motivos = _motivos;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Un cargo adicional sobre ${widget.comprobante.datos.numero}. No '
          'entra a la caja: si lo cobras, anótalo como ingreso.',
        ),
        const SizedBox(height: 12),
        if (motivos == null)
          _error == null ? const LinearProgressIndicator() : Text(_error!)
        else
          Wrap(
            spacing: 8,
            children: [
              for (final MapEntry(:key, :value) in motivos.entries)
                ChoiceChip(
                  label: Text(value),
                  selected: _motivo == key,
                  onSelected: (_) => setState(() => _motivo = key),
                ),
            ],
          ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('debito-descripcion'),
          controller: _descripcion,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Detalle'),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('debito-monto'),
          controller: _monto,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: soloDecimal,
          decoration: const InputDecoration(
            labelText: 'Monto (incluye IGV)',
            prefixText: 'S/ ',
          ),
        ),
        const SizedBox(height: 16),
        BotonEnviar(
          texto: 'Emitir nota de débito',
          enviar: _motivo == null ? null : _emitir,
        ),
      ],
    );
  }
}
