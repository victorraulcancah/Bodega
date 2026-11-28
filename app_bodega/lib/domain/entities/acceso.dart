/// Un rol creado por la bodega: qué puede ver y hacer quien lo tiene.
class Rol {
  final int id;
  final String nombre;
  final Set<String> permisos;

  /// Cuántos usuarios lo tienen.
  final int usuarios;

  const Rol({
    required this.id,
    required this.nombre,
    required this.permisos,
    this.usuarios = 0,
  });
}

/// Un usuario de la bodega.
class Empleado {
  final int id;
  final String nombre;
  final String email;
  final bool esDueno;
  final int? rolId;
  final String rolNombre;
  final bool activo;

  const Empleado({
    required this.id,
    required this.nombre,
    required this.email,
    required this.rolNombre,
    this.esDueno = false,
    this.rolId,
    this.activo = true,
  });
}

/// Lo que se puede repartir de un módulo.
class ModuloPermisos {
  final String modulo;
  final String nombre;
  final List<({String clave, String nombre})> acciones;

  const ModuloPermisos({
    required this.modulo,
    required this.nombre,
    required this.acciones,
  });
}
