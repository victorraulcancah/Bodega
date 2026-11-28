import '../../core/network/api_client.dart';
import '../../domain/entities/venta.dart';
import '../../domain/repositories/medios_pago_repository.dart';
import 'mapeos.dart';

class MediosPagoApi implements MediosPagoRepository {
  MediosPagoApi(this._api);

  final ApiClient _api;

  @override
  Future<List<MedioPago>> listar({bool todos = false}) async {
    final respuesta = await _api.obtener('medios-pago', {
      if (todos) 'todos': '1',
    });
    return lista(respuesta['data']).map(medioPagoDe).toList();
  }

  @override
  Future<void> crear({
    required String nombre,
    required TipoPago tipo,
    String? detalle,
  }) => _api.enviar('medios-pago', {
    'nombre': nombre,
    'tipo': tipo.name,
    'detalle': detalle,
  });

  @override
  Future<void> actualizar(
    int id, {
    required String nombre,
    required bool activo,
    String? detalle,
  }) => _api.reemplazar('medios-pago/$id', {
    'nombre': nombre,
    'activo': activo,
    'detalle': detalle,
  });

  @override
  Future<void> eliminar(int id) => _api.eliminar('medios-pago/$id');
}
