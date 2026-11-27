import 'package:flutter/foundation.dart';

import '../entities/producto.dart';

/// Lo que las pantallas necesitan del catálogo. Hoy lo cumple la demo en
/// memoria; después, una implementación contra la API.
abstract class CatalogoRepository implements Listenable {
  List<Producto> get productos;
  List<Clasificacion> get marcas;
  List<Clasificacion> get categorias;

  Producto producto(int id);

  /// Del más reciente al más antiguo.
  List<Movimiento> movimientos(int productoId);

  /// Si [padre] es null crea una marca; si no, una submarca de esa marca.
  void agregarMarca(String nombre, {String? padre});

  void agregarCategoria(String nombre, {String? padre});

  /// Guarda un producto nuevo y lo devuelve con su id.
  Producto crear(Producto producto);

  void comprar(
    int productoId,
    Presentacion presentacion,
    double cantidad,
    double costoTotal,
  );

  void vender(
    int productoId,
    Presentacion presentacion,
    double cantidad,
    double precio,
  );
}
