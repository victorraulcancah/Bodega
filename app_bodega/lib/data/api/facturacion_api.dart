import 'dart:typed_data';

import '../../core/network/api_client.dart';
import '../../core/paginas.dart';
import '../../core/utils/format.dart';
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
  Future<List<ComprobanteResumen>> listar(
    DateTime desde,
    DateTime hasta, {
    TipoComprobante? tipo,
    int pagina = 1,
  }) async {
    final respuesta = await _api.obtener('comprobantes', {
      'desde': fechaApi(desde),
      'hasta': fechaApi(hasta),
      if (tipo != null) 'tipo': claveComprobante(tipo),
      'por_pagina': '$filasPorPagina',
      'page': '$pagina',
    });
    return lista(respuesta['data']).map(comprobanteResumenDe).toList();
  }

  @override
  Future<ComprobanteCompleto> detalle(int id) async {
    final respuesta = await _api.obtener('comprobantes/$id');
    return comprobanteCompletoDe(respuesta['data'] as Json);
  }

  @override
  Future<Map<String, String>> motivosDebito() async {
    final respuesta = await _api.obtener('facturacion/catalogos');
    final motivos = (respuesta['data'] as Json)['motivos_debito'] as Json;
    return motivos.cast<String, String>();
  }

  @override
  Future<ComprobanteCompleto> notaDebito(
    int comprobanteId, {
    required String motivo,
    required String descripcion,
    required double monto,
    required String referencia,
  }) async {
    final respuesta = await _api.enviar('notas', {
      'tipo': 'nota_debito',
      'comprobante_id': comprobanteId,
      'motivo_codigo': motivo,
      'motivo_descripcion': descripcion,
      'referencia_externa': referencia,
      'detalles': [
        {'descripcion': descripcion, 'cantidad': 1, 'precio': monto},
      ],
    }, espera: const Duration(seconds: 75));
    return comprobanteCompletoDe(respuesta['data'] as Json);
  }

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
  Future<List<Distrito>> distritos() async {
    final respuesta = await _api.obtener('facturacion/ubigeos');
    return [
      for (final d in lista(respuesta['data']))
        Distrito(
          codigo: d['codigo'] as String,
          nombre: d['distrito'] as String,
          provincia: d['provincia'] as String,
          departamento: d['departamento'] as String,
        ),
    ];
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
