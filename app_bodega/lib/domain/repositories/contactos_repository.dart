import '../entities/gestion.dart';

/// Clientes y proveedores.
abstract class ContactosRepository {
  Future<List<Contacto>> listar(TipoContacto tipo);

  /// Sin [id] crea uno nuevo.
  Future<Contacto> guardar(
    TipoContacto tipo, {
    int? id,
    required String nombre,
    String? documento,
    String? telefono,
    String? direccion,
  });

  Future<void> eliminar(TipoContacto tipo, int id);
}
