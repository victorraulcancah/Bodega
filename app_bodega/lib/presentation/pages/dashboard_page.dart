import 'package:flutter/material.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/resumen_dashboard.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';

/// Primera pantalla: las cifras del día y de la semana. Cada tarjeta lleva a
/// su módulo.
class DashboardPage extends StatelessWidget {
  final AppModulo modulo;
  final ResumenDashboard resumen;

  /// Abre otro módulo por su `slug`.
  final ValueChanged<String> onAbrir;

  /// Las acciones del botón "Acciones" que ya funcionan.
  final Map<String, VoidCallback> construidas;

  const DashboardPage({
    super.key,
    required this.modulo,
    required this.onAbrir,
    this.resumen = const ResumenDashboard(),
    this.construidas = const {},
  });

  static const _dias = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

  @override
  Widget build(BuildContext context) {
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
        'En caja',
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

    return Stack(
      children: [
        Column(
          children: [
            AppPageHeader(
              icon: modulo.iconoActivo,
              title: modulo.titulo,
              subtitle: 'Resumen de tu bodega',
            ),
            Expanded(
              child: ListView(
                // Abajo queda libre para que "Acciones" no tape el final.
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
                children: [
                  LayoutBuilder(
                    builder: (context, limites) {
                      const separacion = 12.0;
                      final columnas = limites.maxWidth >= 560 ? 3 : 2;
                      final ancho =
                          (limites.maxWidth - separacion * (columnas - 1)) /
                          columnas;

                      // Wrap y no una grilla de alto fijo: así no se desborda
                      // con la letra grande del teléfono.
                      return Wrap(
                        spacing: separacion,
                        runSpacing: separacion,
                        children: [
                          for (final (slug, nombre, monto, icono, color)
                              in indicadores)
                            SizedBox(
                              width: ancho,
                              child: AppStatCard(
                                icon: icono,
                                label: nombre,
                                value: formatMoney(monto),
                                color: color,
                                onTap: () => onAbrir(slug),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  _Seccion(
                    titulo: 'Ventas de la semana',
                    child: resumen.hayVentasEnLaSemana
                        ? AppGroupedBarChart(
                            labels: _dias,
                            previous: resumen.ventasSemanaAnterior,
                            current: resumen.ventasSemana,
                          )
                        : const _SinDatos('Sin ventas todavía'),
                  ),
                  const SizedBox(height: 16),
                  _Seccion(
                    titulo: 'Productos más vendidos',
                    child: AppBarList(
                      items: resumen.masVendidos,
                      emptyText: 'Sin ventas todavía',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        BotonAcciones(modulo: modulo, construidas: construidas),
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
