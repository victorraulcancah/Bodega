import 'dart:typed_data';

import '../entities/facturacion.dart';

/// La facturación electrónica. Emitir una venta está en `VentasRepository`.
abstract class FacturacionRepository {
  Future<SituacionFacturacion> situacion();

  Future<Uint8List> pdf(int comprobanteId, FormatoPdf formato);

  /// Los emitidos, del más reciente al más antiguo.
  Future<List<ComprobanteResumen>> listar(
    DateTime desde,
    DateTime hasta, {
    TipoComprobante? tipo,
    int pagina = 1,
  });

  Future<ComprobanteCompleto> detalle(int id);

  /// Código y nombre de cada motivo de nota de débito.
  Future<Map<String, String>> motivosDebito();

  /// Un cargo adicional sobre una boleta o factura aceptada.
  Future<ComprobanteCompleto> notaDebito(
    int comprobanteId, {
    required String motivo,
    required String descripcion,
    required double monto,
    required String referencia,
  });

  /// Vuelve a enviar a SUNAT un comprobante o una nota pendientes.
  Future<void> enviar(int comprobanteId);

  /// Para elegir la dirección fiscal de una lista.
  Future<List<Distrito>> distritos();

  /// Solo el dueño. null: todavía no se configuró.
  Future<ConfiguracionSunat?> configuracion();

  /// Guarda y devuelve las advertencias del servidor.
  Future<List<String>> guardar(DatosSunat datos);

  Future<List<Serie>> series();

  /// Desde qué número sigue una serie.
  Future<void> guardarSerie(Serie serie);
}
