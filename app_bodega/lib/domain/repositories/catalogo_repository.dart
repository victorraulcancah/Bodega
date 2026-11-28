import 'package:flutter/foundation.dart';

import '../entities/producto.dart';
import '../logic/recepcion.dart';
import '../logic/reglas_inventario.dart';
import '../logic/venta.dart';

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

  /// Saca del stock lo vendido, sea por empaques o suelto: todo o nada.
  /// Devuelve lo que pasó con cada línea.
  List<Resultado> despachar(List<LineaVenta> lineas);

  /// El producto y la presentación que tienen ese código de barras, o null.
  Hallazgo? buscarPorCodigo(String codigo);

  /// Le pone un código de barras a una presentación que ya existe.
  void asignarCodigo(int productoId, int presentacionId, String codigo);

  /// Registra una compra de varios productos: todo o nada.
  void recibir(List<LineaCompra> lineas);
}
