import 'package:flutter/material.dart';

import '../../core/cambios_en_vivo.dart';
import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../domain/entities/resumen_dashboard.dart';
import '../../domain/repositories/reportes_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';

/// Primera pantalla: las cifras del día y de la semana, que calcula el
/// servidor. Cada tarjeta lleva a su módulo.
class DashboardPage extends StatefulWidget {
  final AppModulo modulo;
  final ReportesRepository reportes;

  /// Cuando avisan (se cobró, se movió la caja) se vuelven a pedir las cifras.
  final List<Listenable> cambios;

  /// Los módulos que el usuario puede abrir.
  final Set<String> visibles;

  /// Abre otro módulo por su `slug`.
  final ValueChanged<String> onAbrir;

  /// Las acciones del botón "Acciones" que ya funcionan.
  final Map<String, VoidCallback> construidas;

  const DashboardPage({
    super.key,
    required this.modulo,
    required this.reportes,
    required this.onAbrir,
    required this.visibles,
    this.cambios = const [],
    this.construidas = const {},
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late final Listenable _cambios = Listenable.merge([
    ...widget.cambios,
    cambiosEnVivo,
  ]);
  ResumenDashboard? _resumen;
  String? _error;
  bool _cargando = false;
  bool _pendiente = false;

  @override
  void initState() {
    super.initState();
    _cambios.addListener(_cargar);
    _cargar();
  }

  @override
  void dispose() {
    _cambios.removeListener(_cargar);
    super.dispose();
  }

  /// Un pedido a la vez; si llega otro aviso, se repite al terminar.
  Future<void> _cargar() async {
    if (_cargando) {
      _pendiente = true;
      return;
    }
    _cargando = true;
    do {
      _pendiente = false;
      try {
        _resumen = await widget.reportes.inicio();
        _error = null;
      } on ApiException catch (e) {
        _error = e.mensaje;
      }
    } while (_pendiente && mounted);
    _cargando = false;
    if (mounted) setState(() {});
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
              subtitle: 'Resumen de tu bodega',
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _cargar,
                child: _contenido(_resumen ?? const ResumenDashboard()),
              ),
            ),
          ],
        ),
        BotonAcciones(modulo: widget.modulo, construidas: widget.construidas),
      ],
    );
  }

  static const _dias = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

  Widget _contenido(ResumenDashboard resumen) {
    final cargando = _resumen == null && _error == null;
    final error = _error;
    final indicadores = [
      (
        'ventas',
        'Ventas de hoy',
        resumen.ventasHoy,
        Icons.point_of_sale,
        const Color(0xFF16A34A),
      ),
      (
        'compras',
        'Compras de hoy',
        resumen.comprasHoy,
        Icons.shopping_cart,
        const Color(0xFF7C3AED),
      ),
      (
        'ganancias',
        'Ganancia de hoy',
        resumen.gananciaHoy,
        Icons.trending_up,
        const Color(0xFF2563EB),
      ),
      (
        'caja',
        _resumen != null && resumen.enCaja == null ? 'Caja cerrada' : 'En caja',
        resumen.enCaja,
        Icons.account_balance_wallet,
        const Color(0xFF0E90C7),
      ),
      (
        'cuentas-por-cobrar',
        'Por cobrar',
        resumen.porCobrar,
        Icons.request_quote,
        const Color(0xFFD97706),
      ),
      (
        'cuentas-por-pagar',
        'Por pagar',
        resumen.porPagar,
        Icons.money_off,
        const Color(0xFFDC2626),
      ),
    ];

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      // Abajo queda libre para que "Acciones" no tape el final.
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
      children: [
        // Mientras llegan, los ceros no son todavía la cifra.
        if (cargando) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 12),
        ],
        if (error != null) ...[
          Text(
            '$error Desliza hacia abajo para reintentar.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
        ],
        LayoutBuilder(
          builder: (context, limites) {
            const separacion = 12.0;
            final columnas = limites.maxWidth >= 560 ? 3 : 2;
            final ancho =
                (limites.maxWidth - separacion * (columnas - 1)) / columnas;

            // Wrap y no una grilla de alto fijo: así no se desborda con la
            // letra grande del teléfono.
            return Wrap(
              spacing: separacion,
              runSpacing: separacion,
              children: [
                for (final (slug, nombre, monto, icono, color) in indicadores)
                  // Cada quien ve solo las cifras de lo que puede abrir.
                  if (widget.visibles.contains(slug))
                    SizedBox(
                      width: ancho,
                      child: AppStatCard(
                        icon: icono,
                        label: nombre,
                        value: formatMoney(monto ?? 0),
                        color: color,
                        onTap: () => widget.onAbrir(slug),
                      ),
                    ),
              ],
            );
          },
        ),
        if (widget.visibles.contains('ventas')) ...[
          const SizedBox(height: 16),
          _Seccion(
            titulo: 'Ventas de la semana',
            child: resumen.hayVentasEnLaSemana
                ? AppBarList(
                    items: [
                      for (final d in resumen.semana)
                        (
                          label: '${_dias[d.fecha.weekday - 1]} ${d.fecha.day}',
                          value: d.total,
                        ),
                    ],
                    emptyText: 'Todavía no hay datos',
                  )
                : const _SinDatos('Todavía no hay datos'),
          ),
          const SizedBox(height: 16),
          _Seccion(
            titulo: 'Productos más vendidos',
            child: AppBarList(
              items: resumen.masVendidos,
              emptyText: 'Todavía no hay datos',
            ),
          ),
        ],
      ],
    );
  }
}

class _Seccion extends StatelessWidget {
  final String titulo;
  final Widget child;

  const _Seccion({required this.titulo, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            titulo,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _SinDatos extends StatelessWidget {
  final String texto;

  const _SinDatos(this.texto);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        texto,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
