import 'package:flutter/foundation.dart';

import '../domain/entities/producto.dart';
import '../domain/logic/reglas_inventario.dart';
import '../domain/repositories/catalogo_repository.dart';

/// Catálogo de demostración: vive en memoria y se reinicia al cerrar la app.
class CatalogoDemo extends ChangeNotifier implements CatalogoRepository {
  CatalogoDemo() {
    _sembrar();
  }

  final List<Producto> _productos = [];
  final Map<int, List<Movimiento>> _movimientos = {};
  int _siguienteId = 1;

  final List<Clasificacion> _marcas = [
    const Clasificacion('Costeño', ['Extra', 'Integral']),
    const Clasificacion('San Jorge', ['Soda', 'Wafer']),
    const Clasificacion('Gloria', ['Evaporada', 'Yogurt']),
  ];

  final List<Clasificacion> _categorias = [
    const Clasificacion('Abarrotes', ['Arroz', 'Azúcar', 'Menestras']),
    const Clasificacion('Galletas', ['Saladas', 'Dulces']),
    const Clasificacion('Lácteos', ['Leche', 'Yogurt']),
    const Clasificacion('Bebidas', ['Gaseosas', 'Aguas']),
  ];

  @override
  List<Producto> get productos => List.unmodifiable(_productos);

  @override
  List<Clasificacion> get marcas => List.unmodifiable(_marcas);

  @override
  List<Clasificacion> get categorias => List.unmodifiable(_categorias);

  @override
  Producto producto(int id) => _productos.firstWhere((p) => p.id == id);

  @override
  List<Movimiento> movimientos(int productoId) =>
      List.unmodifiable((_movimientos[productoId] ?? const []).reversed);

  @override
  void agregarMarca(String nombre, {String? padre}) =>
      _agregar(_marcas, nombre, padre);

  @override
  void agregarCategoria(String nombre, {String? padre}) =>
      _agregar(_categorias, nombre, padre);

  void _agregar(List<Clasificacion> lista, String nombre, String? padre) {
    final limpio = nombre.trim();
    if (limpio.isEmpty) return;

    bool igual(String otro) => otro.toLowerCase() == limpio.toLowerCase();

    if (padre == null) {
      if (lista.any((c) => igual(c.nombre))) return;
      lista.add(Clasificacion(limpio));
    } else {
      final i = lista.indexWhere((c) => c.nombre == padre);
      if (i < 0 || lista[i].hijas.any(igual)) return;
      lista[i] = Clasificacion(padre, [...lista[i].hijas, limpio]);
    }
    notifyListeners();
  }

  @override
  Producto crear(Producto producto) {
    final nombre = producto.nombre.trim().toLowerCase();

    if (nombre.isEmpty) {
      throw const ErrorInventario('Escribe el nombre del producto.');
    }
    if (_productos.any((p) => p.nombre.trim().toLowerCase() == nombre)) {
      throw const ErrorInventario('Ya existe un producto con ese nombre.');
    }
    if (!producto.presentaciones.any((p) => p.seVende && p.precioVenta > 0)) {
      throw const ErrorInventario(
        'Pon el precio de al menos una presentación que se venda.',
      );
    }
    if (!producto.presentaciones.any((p) => p.seCompra)) {
      throw const ErrorInventario(
        'Marca en qué presentación compras el producto.',
      );
    }

    final nuevo = producto.copyWith(id: _siguienteId++);
    _productos.add(nuevo);
    notifyListeners();
    return nuevo;
  }

  @override
  void comprar(
    int productoId,
    Presentacion presentacion,
    double cantidad,
    double costoTotal,
  ) => _aplicar(
    registrarCompra(producto(productoId), presentacion, cantidad, costoTotal),
  );

  @override
  void vender(
    int productoId,
    Presentacion presentacion,
    double cantidad,
    double precio,
  ) => _aplicar(
    registrarVenta(
      producto(productoId),
      presentacion,
      cantidad,
      precio: precio,
    ),
  );

  void _aplicar(Resultado resultado) {
    final id = resultado.producto.id;
    final i = _productos.indexWhere((p) => p.id == id);
    _productos[i] = resultado.producto;
    (_movimientos[id] ??= []).add(resultado.movimiento);
    notifyListeners();
  }

  /// Tres formas típicas de comprar y vender en una bodega.
  void _sembrar() {
    // 1. A granel: se compra por saco y se vende por kilo.
    const saco = Presentacion(
      id: 4,
      nombre: 'Saco 50 kg',
      factor: 50,
      codigoSunat: 'SA',
      seCompra: true,
      precioVenta: 185,
    );
    const kilo = Presentacion(
      id: 1,
      nombre: 'Kilo',
      factor: 1,
      codigoSunat: 'KGM',
      precioVenta: 4.2,
    );
    final granel = crear(
      const Producto(
        nombre: 'Arroz Costeño a granel',
        marca: 'Costeño',
        submarca: 'Extra',
        categoria: 'Abarrotes',
        subcategoria: 'Arroz',
        unidadBase: UnidadBase.kilogramo,
        presentaciones: [
          kilo,
          Presentacion(
            id: 2,
            nombre: 'Medio kilo',
            factor: 0.5,
            precioVenta: 2.2,
          ),
          Presentacion(
            id: 3,
            nombre: 'Arroba 11.5 kg',
            factor: 11.5,
            precioVenta: 45,
          ),
          saco,
        ],
      ),
    );
    comprar(granel.id, saco, 3, 495);
    vender(granel.id, kilo, 12.5, 4.2);

    // 2. Ya empaquetado: se compra por fardo y se vende por bolsa.
    const fardo = Presentacion(
      id: 2,
      nombre: 'Fardo x 10',
      factor: 10,
      codigoSunat: 'BE',
      seCompra: true,
      precioVenta: 235,
    );
    const bolsa = Presentacion(
      id: 1,
      nombre: 'Unidad',
      factor: 1,
      precioVenta: 24.9,
    );
    final empaquetado = crear(
      const Producto(
        nombre: 'Arroz Costeño Extra bolsa 5 kg',
        marca: 'Costeño',
        submarca: 'Extra',
        categoria: 'Abarrotes',
        subcategoria: 'Arroz',
        unidadBase: UnidadBase.unidad,
        presentaciones: [bolsa, fardo],
      ),
    );
    comprar(empaquetado.id, fardo, 4, 880);
    vender(empaquetado.id, bolsa, 3, 24.9);

    // 3. Caja de galletas: se vende por paquete, six pack o caja.
    const caja = Presentacion(
      id: 3,
      nombre: 'Caja x 48',
      factor: 48,
      codigoSunat: 'BX',
      seCompra: true,
      precioVenta: 34,
    );
    const sixPack = Presentacion(
      id: 2,
      nombre: 'Six pack',
      factor: 6,
      codigoSunat: 'PK',
      precioVenta: 4.5,
    );
    final galletas = crear(
      const Producto(
        nombre: 'Galleta Soda San Jorge',
        marca: 'San Jorge',
        submarca: 'Soda',
        categoria: 'Galletas',
        subcategoria: 'Saladas',
        unidadBase: UnidadBase.unidad,
        presentaciones: [
          Presentacion(id: 1, nombre: 'Unidad', factor: 1, precioVenta: 0.8),
          sixPack,
          caja,
        ],
      ),
    );
    comprar(galletas.id, caja, 5, 135);
    vender(galletas.id, sixPack, 4, 4.5);
  }
}
