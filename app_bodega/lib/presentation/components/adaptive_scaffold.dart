import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';

/// Destino de la navegación principal.
class AppDestination {
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const AppDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });
}

/// Scaffold con navegación Material 3 según el ancho: barra flotante abajo en
/// celular y riel lateral en tablet. Con menos de 2 destinos no muestra
/// navegación (Material pide mínimo 2).
class AdaptiveScaffold extends StatelessWidget {
  final PreferredSizeWidget? appBar;
  final List<AppDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget body;

  const AdaptiveScaffold({
    super.key,
    this.appBar,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    final showNav = destinations.length >= 2;
    final isTablet =
        MediaQuery.sizeOf(context).width >= AppConstants.tabletBreakpoint;

    return Scaffold(
      appBar: appBar,
      body: isTablet && showNav
          ? Row(
              children: [
                _Riel(
                  destinations: destinations,
                  selectedIndex: selectedIndex,
                  onDestinationSelected: onDestinationSelected,
                ),
                Expanded(child: body),
              ],
            )
          : body,
      bottomNavigationBar: !isTablet && showNav
          ? _BarraFlotante(
              destinations: destinations,
              selectedIndex: selectedIndex,
              onDestinationSelected: onDestinationSelected,
            )
          : null,
    );
  }
}

/// La barra inferior, separada de los bordes, redondeada y con sombra.
class _BarraFlotante extends StatelessWidget {
  final List<AppDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  const _BarraFlotante({
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final oscuro = theme.brightness == Brightness.dark;
    final borde = BorderRadius.circular(28);

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: borde,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: oscuro ? 0.4 : 0.12),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: borde,
            // El margen inferior del teléfono ya lo puso el SafeArea.
            child: MediaQuery.removePadding(
              context: context,
              removeBottom: true,
              child: MediaQuery.withClampedTextScaling(
                // Las etiquetas son de una sola palabra y no deben partirse:
                // crecen con la letra del sistema hasta 1.15x.
                maxScaleFactor: 1.15,
                child: NavigationBar(
                  selectedIndex: selectedIndex,
                  onDestinationSelected: onDestinationSelected,
                  labelPadding: const EdgeInsets.only(top: 2),
                  destinations: [
                    for (final d in destinations)
                      NavigationDestination(
                        icon: Icon(d.icon),
                        selectedIcon: Icon(d.selectedIcon),
                        label: d.label,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// El riel de la tablet. Con muchos módulos y poca altura se puede deslizar.
class _Riel extends StatelessWidget {
  final List<AppDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  const _Riel({
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        border: Border(right: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        right: false,
        child: LayoutBuilder(
          builder: (context, limites) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: limites.maxHeight),
              child: IntrinsicHeight(
                child: NavigationRail(
                  selectedIndex: selectedIndex,
                  labelType: NavigationRailLabelType.all,
                  onDestinationSelected: onDestinationSelected,
                  destinations: [
                    for (final d in destinations)
                      NavigationRailDestination(
                        icon: Icon(d.icon),
                        selectedIcon: Icon(d.selectedIcon),
                        label: Text(d.label),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
