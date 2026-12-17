import '../../core/network/api_client.dart';
import '../../domain/repositories/asistente_repository.dart';

class AsistenteApi implements AsistenteRepository {
  AsistenteApi(this._api);

  final ApiClient _api;

  @override
  Future<RespuestaAsistente> preguntar(
    String pregunta, {
    String anterior = '',
    String pantalla = '',
  }) async {
    String corto(String texto) =>
        texto.length > 300 ? texto.substring(0, 300) : texto;

    final consulta = Uri(
      queryParameters: {
        'pregunta': corto(pregunta),
        'anterior': corto(anterior),
        'pantalla': pantalla,
      },
    ).query;
    final respuesta = await _api.obtener('asistente?$consulta');
    final datos = respuesta['data'] as Json;

    return RespuestaAsistente(
      texto: datos['texto'] as String,
      sugerencias: [
        for (final s in datos['sugerencias'] as List? ?? const []) s as String,
      ],
      ir: datos['ir'] as String?,
      muestrame: datos['muestrame'] as String?,
    );
  }
}
