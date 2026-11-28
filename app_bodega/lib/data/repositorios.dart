import 'package:flutter/foundation.dart';

import '../core/network/api_client.dart';
import '../domain/repositories/acceso_repository.dart';
import '../domain/repositories/caja_repository.dart';
import '../domain/repositories/catalogo_repository.dart';
import '../domain/repositories/compras_repository.dart';
import '../domain/repositories/contactos_repository.dart';
import '../domain/repositories/cuentas_repository.dart';
import '../domain/repositories/facturacion_repository.dart';
import '../domain/repositories/medios_pago_repository.dart';
import '../domain/repositories/reportes_repository.dart';
import '../domain/repositories/ventas_repository.dart';
import 'api/acceso_api.dart';
import 'api/caja_api.dart';
import 'api/catalogo_api.dart';
import 'api/compras_api.dart';
import 'api/facturacion_api.dart';
import 'api/gestion_api.dart';
import 'api/medios_pago_api.dart';
import 'api/ventas_api.dart';

/// Todo lo que las pantallas usan para trabajar con los datos de una sesión.
class Repositorios {
  final CatalogoRepository catalogo;
  final VentasRepository ventas;
  final ComprasRepository compras;
  final AccesoRepository acceso;
  final MediosPagoRepository medios;
  final CajaRepository caja;
  final FacturacionRepository facturacion;
  final ContactosRepository contactos;
  final CuentasRepository cuentas;
  final ReportesRepository reportes;

  const Repositorios({
    required this.catalogo,
    required this.ventas,
    required this.compras,
    required this.acceso,
    required this.medios,
    required this.caja,
    required this.facturacion,
    required this.contactos,
    required this.cuentas,
    required this.reportes,
  });

  factory Repositorios.api(ApiClient api) {
    final catalogo = CatalogoApi(api);
    final caja = CajaApi(api);
    return Repositorios(
      catalogo: catalogo,
      ventas: VentasApi(api, catalogo, alCobrar: caja.refrescar),
      compras: ComprasApi(api, catalogo),
      acceso: AccesoApi(api),
      medios: MediosPagoApi(api),
      caja: caja,
      facturacion: FacturacionApi(api),
      contactos: ContactosApi(api),
      cuentas: CuentasApi(api, alMover: caja.refrescar),
      reportes: ReportesApi(api),
    );
  }

  /// Al cerrar la sesión: nada de una bodega pasa a la siguiente.
  void cerrar() {
    for (final Object repositorio in [catalogo, ventas, caja]) {
      if (repositorio is ChangeNotifier) repositorio.dispose();
    }
  }
}
