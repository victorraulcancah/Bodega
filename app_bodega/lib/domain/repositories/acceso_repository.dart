import '../entities/acceso.dart';

/// Roles y usuarios de la bodega; solo el dueño puede usarlo.
abstract class AccesoRepository {
  Future<List<ModuloPermisos>> permisos();

  Future<List<Rol>> roles();

  /// Sin [id] crea un rol nuevo.
  Future<void> guardarRol({
    int? id,
    required String nombre,
    required Set<String> permisos,
  });

  Future<void> eliminarRol(int id);

  Future<List<Empleado>> usuarios();

  Future<void> crearUsuario({
    required String nombre,
    required String email,
    required String password,
    required int rolId,
  });

  /// Solo se cambia lo que se envía.
  Future<void> actualizarUsuario(
    int id, {
    String? nombre,
    int? rolId,
    bool? activo,
    String? password,
  });
}
