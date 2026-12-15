import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';

/// La estructura de la app: el [menu] a la izquierda. En celular se desliza
/// desde el borde o se abre con el botón del encabezado; en tablet queda fijo.
class AdaptiveScaffold extends StatelessWidget {
  /// Para abrir y cerrar el menú desde fuera.
  final GlobalKey<ScaffoldState>? llave;
  final Widget menu;
  final Widget body;

  const AdaptiveScaffold({
    super.key,
    this.llave,
    required this.menu,
    required this.body,
  });

  /// Con este ancho el menú se queda a la vista.
  static bool menuFijo(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= AppConstants.tabletBreakpoint;

  @override
  Widget build(BuildContext context) {
    final fijo = menuFijo(context);
    // Abajo se respeta la barra de gestos del teléfono.
    final contenido = SafeArea(top: false, left: !fijo, child: body);

    return Scaffold(
      key: llave,
      drawer: fijo ? null : Drawer(width: 280, child: menu),
      body: fijo
          ? Row(
              children: [
                SizedBox(width: 260, child: menu),
                const VerticalDivider(width: 1),
                Expanded(child: contenido),
              ],
            )
          : contenido,
    );
  }
}
