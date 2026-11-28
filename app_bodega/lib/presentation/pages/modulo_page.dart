import 'package:flutter/material.dart';

import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';

/// Pantalla de un módulo que todavía no está construido: encabezado, estado
/// vacío y el botón "Acciones". Cuando un módulo tenga su propia pantalla, se
/// agrega en `MainShellPage` y esta sigue sirviendo a los demás.
class ModuloPage extends StatelessWidget {
  final AppModulo modulo;

  /// Las acciones que ya funcionan aunque el módulo no tenga pantalla propia.
  final Map<String, VoidCallback> construidas;

  /// Qué decir mientras no haya pantalla propia.
  final String mensaje;

  const ModuloPage({
    super.key,
    required this.modulo,
    this.construidas = const {},
    this.mensaje = 'Este módulo está en construcción.',
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Column(
          children: [
            AppPageHeader(icon: modulo.iconoActivo, title: modulo.titulo),
            Expanded(
              child: AppEmptyState(
                icon: modulo.icono,
                title: modulo.titulo,
                message: mensaje,
              ),
            ),
          ],
        ),
        BotonAcciones(modulo: modulo, construidas: construidas),
      ],
    );
  }
}
