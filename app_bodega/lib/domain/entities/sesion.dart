/// Quien ingresó a la app y su bodega.
class Usuario {
  final int id;
  final String nombre;
  final String email;

  /// Tipo de cuenta en el servidor: "dueno" o "vendedor".
  final String rol;

  /// Cómo se llama su rol: "Dueño", "Cajero"…
  final String rolNombre;

  /// Lo que puede ver y hacer ("ventas.crear"). Lo decide el servidor.
  final Set<String> permisos;
  final String bodega;

  /// Hasta cuándo está pagado el alquiler de la app.
  final DateTime? venceEl;

  /// Días que faltan para que venza, cuando ya conviene avisar.
  final int? diasPorVencer;

  /// Lo que trae el plan de su bodega además de vender ("compras", "credito");
  /// null: el servidor no lo dijo y se muestra todo.
  final Set<String>? funciones;

  const Usuario({
    required this.id,
    required this.nombre,
    required this.email,
    required this.rol,
    required this.bodega,
    this.rolNombre = '',
    this.permisos = const {},
    this.venceEl,
    this.diasPorVencer,
    this.funciones,
  });

  bool get esDueno => rol == 'dueno';

  bool puede(String permiso) => permisos.contains(permiso);

  /// Si el plan de su bodega incluye [funcion].
  bool tieneFuncion(String funcion) =>
      funciones == null || funciones!.contains(funcion);
}

/// El plan de alquiler de la bodega y lo que lleva usado.
class PlanBodega {
  final String nombre;

  /// Los topes: "usuarios", "productos", "comprobantes_mes", "consultas_mes".
  final Map<String, int> limites;
  final Map<String, int> uso;

  const PlanBodega({
    required this.nombre,
    required this.limites,
    required this.uso,
  });
}
