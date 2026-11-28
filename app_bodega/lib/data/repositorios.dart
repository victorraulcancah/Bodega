import 'package:flutter/foundation.dart';

import '../core/network/api_client.dart';
import '../domain/repositories/acceso_repository.dart';
import '../domain/repositories/catalogo_repository.dart';
import '../domain/repositories/compras_repository.dart';
import '../domain/repositories/ventas_repository.dart';
import 'api/acceso_api.dart';
import 'api/catalogo_api.dart';
import 'api/compras_api.dart';
import 'api/ventas_api.dart';

/// Todo lo que las pantallas usan para trabajar con los datos de una sesión.
class Repositorios {
  final CatalogoRepository catalogo;
  final VentasRepository ventas;
  final ComprasRepository compras;
  final AccesoRepository acceso;

  const Repositorios({
    required this.catalogo,
    required this.ventas,
    required this.compras,
    required this.acceso,
  });

  factory Repositorios.api(ApiClient api) {
    final catalogo = CatalogoApi(api);
    return Repositorios(
      catalogo: catalogo,
      ventas: VentasApi(api, catalogo),
      compras: ComprasApi(api, catalogo),
      acceso: AccesoApi(api),
    );
  }

  /// Al cerrar la sesión: nada de una bodega pasa a la siguiente.
  void cerrar() {
    for (final Object repositorio in [catalogo, ventas]) {
      if (repositorio is ChangeNotifier) repositorio.dispose();
    }
  }
}
