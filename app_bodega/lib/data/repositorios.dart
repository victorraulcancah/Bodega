import 'package:flutter/foundation.dart';

import '../core/cambios_en_vivo.dart';
import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../domain/entities/sesion.dart';
import '../domain/repositories/acceso_repository.dart';
import '../domain/repositories/asistente_repository.dart';
import '../domain/repositories/caja_repository.dart';
import '../domain/repositories/catalogo_repository.dart';
import '../domain/repositories/compras_repository.dart';
import '../domain/repositories/contactos_repository.dart';
import '../domain/repositories/copia_catalogo.dart';
import '../domain/repositories/cuentas_repository.dart';
import '../domain/repositories/facturacion_repository.dart';
import '../domain/repositories/medios_pago_repository.dart';
import '../domain/repositories/reportes_repository.dart';
import '../domain/repositories/ventas_repository.dart';
import 'api/acceso_api.dart';
import 'api/asistente_api.dart';
import 'api/caja_api.dart';
import 'api/catalogo_api.dart';
import 'api/compras_api.dart';
import 'api/facturacion_api.dart';
import 'api/gestion_api.dart';
import 'api/medios_pago_api.dart';
import 'api/tiempo_real.dart';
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
  final AsistenteRepository asistente;

  /// Los avisos en vivo; null en las pruebas que no los usan.
  final TiempoReal? vivo;
  final ApiClient? _api;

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
    required this.asistente,
    this.vivo,
    this._api,
  });

  factory Repositorios.api(
    ApiClient api, {
    TiempoReal? vivo,
    CopiaCatalogo? copia,
  }) {
    final catalogo = CatalogoApi(api, copia: copia);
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
      asistente: AsistenteApi(api),
      vivo: vivo ?? TiempoReal(api),
      api: api,
    );
  }

  /// Empieza a escuchar lo que cambian los demás teléfonos de la bodega y pone
  /// al día lo que ese usuario puede ver.
  void escuchar(Usuario usuario) {
    final productos = const [
      'productos.ver',
      'ventas.crear',
      'compras.crear',
      'almacen.ver',
      'kardex.ver',
      'lista-de-precios.ver',
    ].any(usuario.puede);

    vivo?.iniciar((evento, datos) {
      final todo = evento == reconectado;

      if (todo || evento == 'stock.actualizado') {
        if (productos) _ponerAlDia(datos);
      }
      if (todo ||
          evento == 'stock.actualizado' ||
          evento == 'comprobante.actualizado') {
        if (usuario.puede('ventas.ver')) ventas.cargar();
      }
      if (todo || evento == 'stock.actualizado') {
        if (usuario.puede('caja.ver')) caja.refrescar();
      }
      // Cualquier otro módulo: clientes, precios, caja, fiados, usuarios…
      final modulo = evento == 'datos.actualizados' ? datos['modulo'] : null;
      if (const [
        'productos',
        'presentaciones',
        'clasificaciones',
      ].contains(modulo)) {
        if (productos) _ponerAlDia(const {});
      }
      if (const [
        'caja',
        'abonos',
        'clientes',
        'cuentas-por-cobrar',
        'cuentas-por-pagar',
      ].contains(modulo)) {
        if (usuario.puede('caja.ver')) caja.refrescar();
      }
      if (todo || modulo != null || evento == 'comprobante.actualizado') {
        cambiosEnVivo.avisar();
      }
      // Suspendida o renovada: si ya no puede, el servidor cierra la sesión.
      if (evento == 'empresa.actualizada') {
        _api?.obtener('auth/me').ignore();
      }
    });
  }

  /// Solo los productos que cambiaron; sin lista, todos.
  Future<void> _ponerAlDia(Json datos) async {
    final ids = [
      for (final p in datos['productos'] as List? ?? const [])
        (p as Json)['id'] as int,
    ];
    try {
      ids.isEmpty ? await catalogo.cargar() : await catalogo.refrescar(ids);
    } on ApiException {
      // Se verá en la próxima carga.
    }
  }

  /// Quién entró, antes de cargar nada: lo guardado en el teléfono es suyo y
  /// según lo que puede ver.
  void preparar(Usuario usuario) {
    if (catalogo case final CatalogoApi api) {
      final permisos = usuario.permisos.toList()..sort();
      api.dueno = '${usuario.id}|${permisos.join(',')}';
    }
  }

  /// Al salir de la sesión se borra lo guardado en el teléfono.
  Future<void> olvidar() async {
    if (catalogo case final CatalogoApi api) await api.olvidar();
  }

  /// Al cerrar la sesión: nada de una bodega pasa a la siguiente.
  void cerrar() {
    vivo?.detener();
    for (final Object repositorio in [catalogo, ventas, caja]) {
      if (repositorio is ChangeNotifier) repositorio.dispose();
    }
  }
}
