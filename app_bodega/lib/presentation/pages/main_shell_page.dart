import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/constants/app_constants.dart';
import '../../data/catalogo_demo.dart';
import '../../data/ventas_demo.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../../domain/repositories/ventas_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/modulos.dart';
import 'dashboard_page.dart';
import 'mas_modulos_page.dart';
import 'modulo_page.dart';
import 'nueva_venta_page.dart';
import 'producto_form_page.dart';
import 'productos_page.dart';
import 'recepcion_page.dart';
import 'ventas_page.dart';

/// Cuántos lugares tiene la barra inferior del celular; si hay más módulos, el
/// último es "Más".
const _maxEnBarra = 5;

/// Contenedor principal: la navegación y el módulo abierto. No tiene barra
/// superior: cada módulo pone su encabezado (`AppPageHeader`).
class MainShellPage extends StatefulWidget {
  final List<AppModulo> modulos;

  /// De dónde salen los productos. Sin uno, usa el de demostración.
  final CatalogoRepository? catalogo;

  /// Dónde se guardan las ventas. Sin uno, usa el de demostración.
  final VentasRepository? ventas;

  const MainShellPage({
    super.key,
    this.modulos = modulosApp,
    this.catalogo,
    this.ventas,
  });

  @override
  State<MainShellPage> createState() => _MainShellPageState();
}

class _MainShellPageState extends State<MainShellPage> {
  late final CatalogoRepository _catalogo = widget.catalogo ?? CatalogoDemo();
  late final VentasRepository _ventas = widget.ventas ?? VentasDemo(_catalogo);
  int _index = 0;

  /// Muestra la lista "Más" en vez de un módulo.
  bool _mostrandoMas = false;

  void _abrir(int index) {
    setState(() {
      _index = index;
      _mostrandoMas = false;
    });
  }

  void _abrirPorSlug(String slug) {
    final index = widget.modulos.indexWhere((m) => m.slug == slug);
    if (index >= 0) _abrir(index);
  }

  void _empujar(Widget pagina) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => pagina));

  void _recibir({bool escanear = false}) =>
      _empujar(RecepcionPage(catalogo: _catalogo, escanearAlAbrir: escanear));

  void _nuevoProducto() => _empujar(ProductoFormPage(catalogo: _catalogo));

  void _vender({int? productoId, bool escanear = false}) => _empujar(
    NuevaVentaPage(
      catalogo: _catalogo,
      ventas: _ventas,
      productoInicial: productoId,
      escanearAlAbrir: escanear,
    ),
  );

  /// La pantalla de cada módulo. Los que aún no tienen la suya muestran la
  /// genérica.
  Widget _contenido(AppModulo modulo) => switch (modulo.slug) {
    'dashboard' => DashboardPage(
      modulo: modulo,
      onAbrir: _abrirPorSlug,
      construidas: {
        'Nueva nota de venta': _vender,
        'Registrar compra': _recibir,
        'Nuevo producto': _nuevoProducto,
      },
    ),
    'ventas' => VentasPage(
      modulo: modulo,
      ventas: _ventas,
      onNuevaVenta: _vender,
    ),
    'compras' => ModuloPage(
      modulo: modulo,
      mensaje:
          'Para recibir mercadería usa "Acciones" → "Registrar compra". '
          'El historial de compras está en construcción.',
      construidas: {
        'Registrar compra': _recibir,
        'Escanear producto': () => _recibir(escanear: true),
      },
    ),
    'productos' => ProductosPage(
      modulo: modulo,
      catalogo: _catalogo,
      onVender: (id) => _vender(productoId: id),
    ),
    _ => ModuloPage(modulo: modulo),
  };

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
              : _contenido(actual),
        ),
      ),
    );
  }
}
