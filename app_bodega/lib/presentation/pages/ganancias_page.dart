import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/logic/medidas.dart';
import '../../domain/repositories/reportes_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../widgets/datos_remotos.dart';
import '../widgets/filtros.dart';
import '../widgets/periodo.dart';

/// Cuánto se vendió, cuánto costó y cuánto quedó.
class GananciasPage extends StatefulWidget {
  final AppModulo modulo;
  final ReportesRepository reportes;

  const GananciasPage({
    super.key,
    required this.modulo,
    required this.reportes,
  });

  @override
  State<GananciasPage> createState() => _GananciasPageState();
}

class _GananciasPageState extends State<GananciasPage> {
  Periodo _periodo = Periodo.mes;

  Future<void> _filtrar() async {
    final nuevo = await pedirFiltros<Periodo>(
      context,
      actual: _periodo,
      vacio: Periodo.mes,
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

  Widget _contenido(BuildContext context, Ganancias g) {
    final theme = Theme.of(context);
    final fuerte = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w800,
    );

    Widget fila(String etiqueta, String valor, [TextStyle? estilo]) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(etiqueta, style: estilo)),
          Text(valor, style: estilo),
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
              const Text('Ganancia'),
              Text(
                formatMoney(g.ganancia),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: g.ganancia < 0 ? theme.colorScheme.error : null,
                ),
              ),
              const Divider(height: 24),
              fila('Vendido', formatMoney(g.total)),
              fila('Costo de lo vendido', '− ${formatMoney(g.costo)}'),
              fila('Ventas', '${g.cantidad}'),
            ],
          ),
        ),
        if (g.cantidad == 0)
          const AppEmptyState(
            icon: Icons.trending_up,
            title: 'Sin ventas',
            message: 'No hay ventas en este periodo.',
          ),
        if (g.porDia.isNotEmpty) ...[
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Por día', style: fuerte),
                for (final d in g.porDia.reversed)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(DateFormat('dd/MM/yyyy').format(d.fecha)),
                    subtitle: Text('Vendido ${formatMoney(d.total)}'),
                    trailing: Text(formatMoney(d.ganancia)),
                  ),
              ],
            ),
          ),
        ],
        if (g.porProducto.isNotEmpty) ...[
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Por producto', style: fuerte),
                for (final p in g.porProducto)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(p.producto),
                    subtitle: Text(
                      '${textoCantidad(p.unidades)} ${p.unidad.simbolo} · '
                      'vendido ${formatMoney(p.importe)}',
                    ),
                    trailing: Text(formatMoney(p.ganancia)),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      AppPageHeader(
        icon: widget.modulo.iconoActivo,
        title: widget.modulo.titulo,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: BarraFiltros(
          descripcion: switch (_periodo) {
            Periodo.hoy => 'Ganancias de hoy',
            Periodo.semana => 'Ganancias de los últimos 7 días',
            Periodo.mes => 'Ganancias de este mes',
          },
          filtros: _periodo == Periodo.mes ? 0 : 1,
          onFiltros: _filtrar,
        ),
      ),
      Expanded(
        child: DatosRemotos<Ganancias>(
          key: ValueKey(_periodo),
          cargar: () =>
              widget.reportes.ganancias(_periodo.desde, _periodo.hasta),
          builder: (context, ganancias, recargar) => RefreshIndicator(
            onRefresh: recargar,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              child: _contenido(context, ganancias),
            ),
          ),
        ),
      ),
    ],
  );
}
