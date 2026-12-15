import 'package:flutter/material.dart';

import '../../domain/entities/sesion.dart';
import '../components/components.dart';

/// Una opción del botón "Acciones" de un módulo.
class AccionModulo {
  final String label;
  final IconData icono;
  final Color color;

  /// El permiso que hace falta para verla ("ventas.crear"); null: ninguno.
  final String? permiso;

  const AccionModulo(this.label, this.icono, this.color, {this.permiso});
}

/// Quién puede abrir un módulo.
enum AccesoModulo {
  /// Quien tenga el permiso `<slug>.ver`.
  porPermiso,

  /// Solo el dueño de la bodega.
  soloDueno,

  /// Cualquiera que haya ingresado.
  todos,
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
  final AccesoModulo acceso;

  /// El permiso para verlo; null: `<slug>.ver`.
  final String? permiso;

  const AppModulo({
    required this.slug,
    required this.titulo,
    required this.icono,
    required this.iconoActivo,
    required this.acciones,
    this.corto,
    this.acceso = AccesoModulo.porPermiso,
    this.permiso,
  });

  bool visiblePara(Usuario usuario) => switch (acceso) {
    AccesoModulo.porPermiso => usuario.puede(permiso ?? '$slug.ver'),
    AccesoModulo.soloDueno => usuario.esDueno,
    AccesoModulo.todos => true,
  };

  /// El mismo módulo con solo las acciones que ese usuario puede usar.
  AppModulo para(Usuario usuario) => AppModulo(
    slug: slug,
    titulo: titulo,
    corto: corto,
    icono: icono,
    iconoActivo: iconoActivo,
    acceso: acceso,
    permiso: permiso,
    acciones: [
      for (final a in acciones)
        if (a.permiso == null || usuario.puede(a.permiso!)) a,
    ],
  );

  AppDestination get destino => AppDestination(
    label: corto ?? titulo,
    icon: icono,
    selectedIcon: iconoActivo,
  );
}

/// Los módulos que ve un usuario, en su orden.
List<AppModulo> modulosPara(Usuario usuario, List<AppModulo> todos) => [
  for (final m in todos)
    if (m.visiblePara(usuario)) m.para(usuario),
];
