import 'dart:typed_data';

import '../entities/facturacion.dart';

/// La facturación electrónica. Emitir una venta está en `VentasRepository`.
abstract class FacturacionRepository {
  Future<SituacionFacturacion> situacion();

  Future<Uint8List> pdf(int comprobanteId, FormatoPdf formato);

  /// Vuelve a enviar a SUNAT un comprobante o una nota pendientes.
  Future<void> enviar(int comprobanteId);

  /// Solo el dueño. null: todavía no se configuró.
  Future<ConfiguracionSunat?> configuracion();

  /// Guarda y devuelve las advertencias del servidor.
  Future<List<String>> guardar(DatosSunat datos);

  Future<List<Serie>> series();

  /// Desde qué número sigue una serie.
  Future<void> guardarSerie(Serie serie);
}
