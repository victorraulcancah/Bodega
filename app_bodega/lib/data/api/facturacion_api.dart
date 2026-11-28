import 'dart:typed_data';

import '../../core/network/api_client.dart';
import '../../domain/entities/facturacion.dart';
import '../../domain/repositories/facturacion_repository.dart';
import 'mapeos.dart';

class FacturacionApi implements FacturacionRepository {
  FacturacionApi(this._api);

  final ApiClient _api;

  @override
  Future<SituacionFacturacion> situacion() async {
    final respuesta = await _api.obtener('facturacion/catalogos');
    return situacionDe(respuesta['data'] as Json);
  }

  @override
  Future<Uint8List> pdf(int comprobanteId, FormatoPdf formato) => _api
      .descargar('comprobantes/$comprobanteId/pdf', {'formato': formato.name});

  @override
  Future<void> enviar(int comprobanteId) => _api.enviar(
    'comprobantes/$comprobanteId/enviar',
    const <String, Object>{},
    espera: const Duration(seconds: 75),
  );

  @override
  Future<ConfiguracionSunat?> configuracion() async {
    final respuesta = await _api.obtener('facturacion/configuracion');
    final datos = respuesta['data'] as Json?;
    return datos == null ? null : configuracionSunatDe(datos);
  }

  @override
  Future<List<String>> guardar(DatosSunat datos) async {
    final certificado = datos.certificado;
    final respuesta = await _api.subir(
      'facturacion/configuracion',
      datosSunatACampos(datos),
      archivos: {
        if (certificado != null)
          'certificado': (nombre: certificado.nombre, bytes: certificado.bytes),
      },
    );
    return (respuesta['advertencias'] as List? ?? const []).cast<String>();
  }

  @override
  Future<List<Serie>> series() async {
    final respuesta = await _api.obtener('facturacion/series');
    return lista(respuesta['data']).map(serieDe).toList();
  }

  @override
  Future<void> guardarSerie(Serie serie) => _api.enviar('facturacion/series', {
    'tipo': serie.tipo,
    'serie': serie.serie,
    'ultimo_numero': serie.ultimoNumero,
  });
}
