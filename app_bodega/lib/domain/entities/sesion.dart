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
  });

  bool get esDueno => rol == 'dueno';

  bool puede(String permiso) => permisos.contains(permiso);
}
