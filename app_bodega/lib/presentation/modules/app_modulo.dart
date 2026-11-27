import 'package:flutter/material.dart';

import '../components/components.dart';

/// Una opción del botón "Acciones" de un módulo.
class AccionModulo {
  final String label;
  final IconData icono;
  final Color color;

  const AccionModulo(this.label, this.icono, this.color);
}

/// Un módulo de la app: lo que se ve en la barra, en "Más" y en su pantalla.
class AppModulo {
  final String slug;
  final String titulo;

  /// Nombre para la barra inferior, donde solo cabe una palabra.
  final String? corto;
  final IconData icono;
  final IconData iconoActivo;
  final List<AccionModulo> acciones;

  const AppModulo({
    required this.slug,
    required this.titulo,
    required this.icono,
    required this.iconoActivo,
    required this.acciones,
    this.corto,
  });

  AppDestination get destino => AppDestination(
    label: corto ?? titulo,
    icon: icono,
    selectedIcon: iconoActivo,
  );
}
