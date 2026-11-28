import 'package:flutter/foundation.dart';

import '../entities/producto.dart';

/// Productos, marcas, categorías y códigos de la bodega. Las operaciones lanzan
/// [ApiException] si no se pueden hacer.
abstract class CatalogoRepository implements Listenable {
  /// Lo último que se trajo del servidor.
  List<Producto> get productos;
  List<Clasificacion> get marcas;
  List<Clasificacion> get categorias;

  bool get cargando;

  /// Por qué falló la última carga.
  String? get error;

  Future<void> cargar();

  Producto? producto(int id);

  /// Mira primero lo cargado y, si no está, pregunta al servidor. null: nadie
  /// tiene ese código.
  Future<Hallazgo?> buscarPorCodigo(String codigo);

  /// Vuelve a pedir esos productos (tras comprar o vender).
  Future<void> refrescar(Iterable<int> ids);

  /// Del más reciente al más antiguo.
  Future<List<Movimiento>> movimientos(int productoId);

  /// Con [padreId] crea una submarca o subcategoría.
  Future<Clasificacion> crearClasificacion(
    TipoClasificacion tipo,
    String nombre, {
    int? padreId,
  });

  Future<Producto> crear(NuevoProducto nuevo);

  /// Le pone un código de barras a una presentación que ya existe.
  Future<Producto> asignarCodigo(int presentacionId, String codigo);
}
