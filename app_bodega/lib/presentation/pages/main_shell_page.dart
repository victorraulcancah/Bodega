import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/constants/app_constants.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/modulos.dart';
import 'mas_modulos_page.dart';
import 'modulo_page.dart';

/// Cuántos lugares tiene la barra inferior del celular; si hay más módulos, el
/// último es "Más".
const _maxEnBarra = 5;

/// Contenedor principal: la navegación y el módulo abierto. No tiene barra
/// superior: cada módulo pone su encabezado (`AppPageHeader`).
class MainShellPage extends StatefulWidget {
  final List<AppModulo> modulos;

  const MainShellPage({super.key, this.modulos = modulosApp});

  @override
  State<MainShellPage> createState() => _MainShellPageState();
}

class _MainShellPageState extends State<MainShellPage> {
  int _index = 0;

  /// Muestra la lista "Más" en vez de un módulo.
  bool _mostrandoMas = false;

  void _abrir(int index) {
    setState(() {
      _index = index;
      _mostrandoMas = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final modulos = widget.modulos;
    final index = _index.clamp(0, modulos.length - 1);
    final actual = modulos[index];

    // En celular la barra muestra los primeros y un "Más" con el resto. En
    // tablet el riel lateral los muestra todos.
    final esTablet =
        MediaQuery.sizeOf(context).width >= AppConstants.tabletBreakpoint;
    final conMas = !esTablet && modulos.length > _maxEnBarra;
    final enBarra = conMas ? _maxEnBarra - 1 : modulos.length;
    final mostrandoMas = conMas && _mostrandoMas;

    return AdaptiveScaffold(
      destinations: [
        for (final m in modulos.take(enBarra)) m.destino,
        if (conMas)
          const AppDestination(
            label: 'Más',
            icon: Icons.more_horiz,
            selectedIcon: Icons.more_horiz,
          ),
      ],
      selectedIndex: mostrandoMas || (conMas && index >= enBarra)
          ? enBarra
          : index,
      onDestinationSelected: (i) {
        HapticFeedback.selectionClick();
        if (conMas && i == enBarra) {
          setState(() => _mostrandoMas = true);
        } else {
          _abrir(i);
        }
      },
      body: AppFadeSwitcher(
        child: KeyedSubtree(
          key: ValueKey(mostrandoMas ? 'mas' : actual.slug),
          child: mostrandoMas
              ? MasModulosPage(
                  modulos: modulos.skip(enBarra).toList(),
                  actual: actual,
                  onSelect: (m) => _abrir(modulos.indexOf(m)),
                )
              // Aquí se enchufa la pantalla propia de cada módulo cuando exista.
              : ModuloPage(modulo: actual),
        ),
      ),
    );
  }
}
