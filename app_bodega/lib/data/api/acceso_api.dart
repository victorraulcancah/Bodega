import '../../core/network/api_client.dart';
import '../../domain/entities/acceso.dart';
import '../../domain/repositories/acceso_repository.dart';
import 'mapeos.dart';

class AccesoApi implements AccesoRepository {
  AccesoApi(this._api);

  final ApiClient _api;

  @override
  Future<List<ModuloPermisos>> permisos() async {
    final respuesta = await _api.obtener('permisos');
    return lista(respuesta['data']).map(moduloPermisosDe).toList();
  }

  @override
  Future<List<Rol>> roles() async {
    final respuesta = await _api.obtener('roles');
    return lista(respuesta['data']).map(rolDe).toList();
  }

  @override
  Future<void> guardarRol({
    int? id,
    required String nombre,
    required Set<String> permisos,
  }) async {
    final datos = {'nombre': nombre, 'permisos': permisos.toList()};
    if (id == null) {
      await _api.enviar('roles', datos);
    } else {
      await _api.reemplazar('roles/$id', datos);
    }
  }

  @override
  Future<void> eliminarRol(int id) => _api.eliminar('roles/$id');

  @override
  Future<List<Empleado>> usuarios() async {
    final respuesta = await _api.obtener('usuarios');
    return lista(respuesta['data']).map(empleadoDe).toList();
  }

  @override
  Future<void> crearUsuario({
    required String nombre,
    required String email,
    required String password,
    required int rolId,
  }) => _api.enviar('usuarios', {
    'name': nombre,
    'email': email,
    'password': password,
    'rol_id': rolId,
  });

  @override
  Future<void> actualizarUsuario(
    int id, {
    String? nombre,
    int? rolId,
    bool? activo,
    String? password,
  }) => _api.reemplazar('usuarios/$id', {
    'name': ?nombre,
    'rol_id': ?rolId,
    'activo': ?activo,
    'password': ?password,
  });
}
