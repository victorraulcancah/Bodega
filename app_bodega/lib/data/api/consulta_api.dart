import '../../core/network/api_client.dart';
import '../../domain/repositories/consulta_repository.dart';

class ConsultaApi implements ConsultaRepository {
  ConsultaApi(this._api);

  final ApiClient _api;

  @override
  Future<DatosDocumento> consultar(String numero) async {
    final respuesta = await _api.obtener('documentos/$numero');
    final datos = respuesta['data'] as Json;

    return DatosDocumento(
      nombre: datos['nombre'] as String,
      nombreComercial: datos['nombre_comercial'] as String?,
      direccion: datos['direccion'] as String?,
      estado: datos['estado'] as String?,
      condicion: datos['condicion'] as String?,
      ubigeo: datos['ubigeo'] as String?,
      departamento: datos['departamento'] as String?,
      provincia: datos['provincia'] as String?,
      distrito: datos['distrito'] as String?,
    );
  }
}
