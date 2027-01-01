import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/facturacion.dart';
import '../../domain/entities/venta.dart';
import '../../domain/repositories/facturacion_repository.dart';
import '../../domain/repositories/ventas_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';
import '../widgets/estado_carga.dart';
import '../widgets/filtros.dart';
import '../widgets/paginas.dart';
import '../widgets/periodo.dart';
import 'nota_venta_page.dart';

/// Las ventas hechas, de hoy o de días atrás. Se vende desde "Acciones".
class VentasPage extends StatefulWidget {
  final AppModulo modulo;
  final VentasRepository ventas;

  /// Abre el mostrador; con [escanear], abre además la cámara. null: el rol no
  /// permite vender.
  final void Function({bool escanear, TipoComprobante? comprobante})?
  onNuevaVenta;

  /// null: el rol no ve comprobantes.
  final FacturacionRepository? facturacion;
  final bool puedeEmitir;
  final bool puedeAnular;

  /// Cambiar una nota de venta; null: sin permiso.
  final Future<Venta?> Function(BuildContext context, Venta venta)? onEditar;

  /// Volver a cobrar una venta con comprobante; null: no vende.
  final void Function(BuildContext context, Venta anulada)? onCorregir;

  const VentasPage({
    super.key,
    required this.modulo,
    required this.ventas,
    required this.onNuevaVenta,
    this.facturacion,
    this.puedeEmitir = false,
    this.puedeAnular = false,
    this.onEditar,
    this.onCorregir,
  });

  @override
  State<VentasPage> createState() => _VentasPageState();
}

class _VentasPageState extends State<VentasPage> {
  Periodo _periodo = Periodo.hoy;
  String _busqueda = '';

  /// Los totales de lo que se está viendo, para la hoja de resumen.
  ResumenVentas _resumenVisto = const ResumenVentas();

  /// Cambia para volver a pedir las de otros días.
  int _version = 0;

  /// El total de un periodo de días lo dice el servidor con la primera página.
  ResumenVentas _resumenDias = const ResumenVentas();

  VentasRepository get _ventas => widget.ventas;

  Future<void> _ver(Venta venta) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => NotaVentaPage(
          venta: venta,
          ventas: _ventas,
          facturacion: widget.facturacion,
          puedeEmitir: widget.puedeEmitir,
          puedeAnular: widget.puedeAnular,
          onEditar: widget.onEditar,
          onCorregir: widget.onCorregir,
        ),
      ),
    );
    // Al volver pudo quedar corregida o anulada.
    if (mounted) setState(() => _version++);
  }

  Future<void> _filtrar() async {
    final nuevo = await pedirFiltros<Periodo>(
      context,
      actual: _periodo,
      vacio: Periodo.hoy,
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

  /// Cuánto se vendió en lo que se está viendo.
  Future<void> _verResumen() {
    final ganancia = _resumenVisto.ganancia;

    return abrirResumen(
      context,
      titulo: switch (_periodo) {
        Periodo.hoy => 'Ventas de hoy',
        Periodo.semana => 'Ventas de los últimos 7 días',
        Periodo.mes => 'Ventas de este mes',
      },
      tarjetas: (_) => TarjetasInfo(
        tarjetas: [
          TarjetaInfo(
            icono: Icons.point_of_sale,
            etiqueta: 'Vendido',
            valor: formatMoney(_resumenVisto.total),
            color: const Color(0xFF16A34A),
          ),
          TarjetaInfo(
            icono: Icons.receipt_long,
            etiqueta: 'Ventas',
            valor: '${_resumenVisto.cantidad}',
            color: const Color(0xFF0E90C7),
          ),
          if (ganancia != null)
            TarjetaInfo(
              icono: Icons.trending_up,
              etiqueta: 'Ganancia',
              valor: formatMoney(ganancia),
              color: const Color(0xFF7C3AED),
            ),
        ],
      ),
    );
  }

  bool _coincide(Venta venta) {
    final texto = [
      venta.numero,
      venta.cliente,
      venta.medio,
      venta.comprobante?.numero,
      for (final l in venta.lineas) l.producto,
    ].whereType<String>().join(' ').toLowerCase();

    return _busqueda
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .every(texto.contains);
  }

  Widget _lista(
    List<Venta> todas,
    ResumenVentas resumen, {
    required Future<void> Function() recargar,
    bool cargando = false,
    Widget? pie,
  }) {
    final lista = todas.where(_coincide).toList();
    _resumenVisto = resumen;

    return RefreshIndicator(
      onRefresh: recargar,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        // Abajo queda libre para que "Acciones" no tape el final.
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
        children: [
          if (cargando && lista.isEmpty)
            const Center(child: CircularProgressIndicator())
          else if (lista.isEmpty)
            AppEmptyState(
              icon: Icons.receipt_long,
              title: todas.isNotEmpty
                  ? 'Ninguna venta coincide'
                  : _periodo == Periodo.hoy
                  ? 'Todavía no hay ventas hoy'
                  : 'Sin ventas en este periodo',
              message: todas.isNotEmpty
                  ? 'Prueba con otro texto.'
                  : 'Las que cobres aparecerán aquí.',
            ),
          for (final venta in lista)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _TarjetaVenta(
                venta: venta,
                conDia: _periodo != Periodo.hoy,
                abrir: () => _ver(venta),
              ),
            ),
          ?pie,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vender = widget.onNuevaVenta;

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
                hint: 'Buscar ventas…',
                onChanged: (v) => setState(() => _busqueda = v),
                filtros: _periodo == Periodo.hoy ? 0 : 1,
                onFiltros: _filtrar,
              ),
            ),
            Expanded(
              // Hoy se actualiza solo; otros días se piden al elegirlos.
              child: _periodo == Periodo.hoy
                  ? ListenableBuilder(
                      listenable: _ventas,
                      builder: (context, _) {
                        final lista = _ventas.ventas;

                        if (lista.isEmpty && _ventas.error != null) {
                          return EstadoCarga(
                            cargando: _ventas.cargando,
                            error: _ventas.error,
                            onReintentar: _ventas.cargar,
                          );
                        }
                        return AlLlegarAlFinal(
                          hayMas: _ventas.hayMas,
                          // Al buscar se miran todas, no solo las primeras.
                          todo: _busqueda.trim().isNotEmpty,
                          cargarMas: _ventas.cargarMas,
                          builder: (context, pie) => _lista(
                            lista,
                            _ventas.resumen,
                            recargar: _ventas.cargar,
                            cargando: _ventas.cargando,
                            pie: pie,
                          ),
                        );
                      },
                    )
                  : DatosPorPaginas<Venta>(
                      key: ValueKey('$_periodo-$_version'),
                      pedir: (pagina) async {
                        final datos = await _ventas.listar(
                          _periodo.desde,
                          _periodo.hasta,
                          pagina: pagina,
                        );
                        if (pagina == 1) _resumenDias = datos.resumen;
                        return datos.ventas;
                      },
                      id: (venta) => venta.id,
                      todo: _busqueda.trim().isNotEmpty,
                      builder: (context, ventas, recargar, pie) => _lista(
                        ventas,
                        _resumenDias,
                        recargar: recargar,
                        pie: pie,
                      ),
                    ),
            ),
          ],
        ),
        BotonAcciones(
          modulo: widget.modulo,
          construidas: {
            'Ver resumen': _verResumen,
            if (vender != null) ...{
              'Nueva nota de venta': vender,
              'Escanear producto': () => vender(escanear: true),
              if (widget.puedeEmitir) ...{
                'Nueva boleta': () =>
                    vender(comprobante: TipoComprobante.boleta),
                'Nueva factura': () =>
                    vender(comprobante: TipoComprobante.factura),
              },
            },
          },
        ),
      ],
    );
  }
}

class _TarjetaVenta extends StatelessWidget {
  final Venta venta;

  /// Fuera de hoy hace falta decir de qué día es.
  final bool conDia;
  final VoidCallback abrir;

  const _TarjetaVenta({
    required this.venta,
    required this.conDia,
    required this.abrir,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final apagado = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final primero = venta.lineas.firstOrNull?.producto ?? 'Venta';
    final otros = venta.lineas.length - 1;
    final cliente = venta.cliente;
    final comprobante = venta.comprobante;
    final hora = DateFormat(conDia ? 'dd/MM HH:mm' : 'HH:mm');

    return AppPressScale(
      child: AppCard(
        onTap: abrir,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${venta.numero} · ${hora.format(venta.fecha)}'
                    '${venta.anulada != null
                        ? ' · Anulada'
                        : venta.cambios.isEmpty
                        ? ''
                        : ' · Corregida'}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    otros <= 0 ? primero : '$primero y $otros más',
                    style: apagado,
                  ),
                  Text(
                    cliente == null ? venta.medio : '${venta.medio} · $cliente',
                    style: apagado,
                  ),
                  if (comprobante != null)
                    Text(
                      '${comprobante.tipo.nombre} ${comprobante.numero}'
                      '${comprobante.estado.sePuedeEnviar || comprobante.estado == EstadoSunat.rechazado ? ' · ${comprobante.estado.nombre}' : ''}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: comprobante.estado == EstadoSunat.aceptado
                            ? theme.colorScheme.primary
                            : theme.colorScheme.error,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              formatMoney(venta.total),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                decoration: venta.anulada == null
                    ? null
                    : TextDecoration.lineThrough,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
