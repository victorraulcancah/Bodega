import 'package:flutter/foundation.dart';

import '../domain/entities/producto.dart';
import '../domain/logic/recepcion.dart';
import '../domain/logic/reglas_inventario.dart';
import '../domain/logic/venta.dart';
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

    final codigos = <String>{};
    for (final presentacion in producto.presentaciones) {
      final codigo = presentacion.codigoBarras?.trim() ?? '';
      if (codigo.isEmpty) continue;
      if (!codigos.add(codigo)) {
        throw ErrorInventario(
          'El código $codigo está repetido en este producto.',
        );
      }
      _exigirCodigoLibre(codigo);
    }

    final nuevo = producto.copyWith(id: _siguienteId++);
    _productos.add(nuevo);
    notifyListeners();
    return nuevo;
  }

  @override
  Hallazgo? buscarPorCodigo(String codigo) {
    final buscado = codigo.trim();
    if (buscado.isEmpty) return null;

    for (final producto in _productos) {
      for (final presentacion in producto.presentaciones) {
        if (presentacion.codigoBarras == buscado) {
          return (producto: producto, presentacion: presentacion);
        }
      }
    }
    return null;
  }

  /// Un código de barras apunta a una sola presentación de un solo producto.
  void _exigirCodigoLibre(String codigo) {
    final usado = buscarPorCodigo(codigo);
    if (usado != null) {
      throw ErrorInventario(
        'El código $codigo ya es de ${usado.producto.nombre} '
        '(${usado.presentacion.nombre}).',
      );
    }
  }

  @override
  void asignarCodigo(int productoId, int presentacionId, String codigo) {
    final limpio = codigo.trim();
    if (limpio.isEmpty) {
      throw const ErrorInventario('El código de barras está vacío.');
    }
    _exigirCodigoLibre(limpio);

    final actual = producto(productoId);
    _reemplazar(
      actual.copyWith(
        presentaciones: [
          for (final p in actual.presentaciones)
            p.id == presentacionId ? p.copyWith(codigoBarras: limpio) : p,
        ],
      ),
    );
    notifyListeners();
  }

  @override
  void recibir(List<LineaCompra> lineas) {
    // Primero se calcula todo; si algo falla no se guarda nada.
    for (final resultado in calcularRecepcion(lineas, producto)) {
      _aplicar(resultado);
    }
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
  List<Resultado> despachar(List<LineaVenta> lineas) {
    final resultados = calcularVenta(lineas, producto);
    resultados.forEach(_aplicar);
    return resultados;
  }

  void _reemplazar(Producto producto) {
    final i = _productos.indexWhere((p) => p.id == producto.id);
    _productos[i] = producto;
  }

  void _aplicar(Resultado resultado) {
    _reemplazar(resultado.producto);
    (_movimientos[resultado.producto.id] ??= []).add(resultado.movimiento);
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
          // Precios propios para las fracciones, algo por encima del kilo.
          Presentacion(id: 5, nombre: '¼ kg', factor: 0.25, precioVenta: 1.2),
          Presentacion(id: 2, nombre: '½ kg', factor: 0.5, precioVenta: 2.2),
          // Se compran y se venden enteros.
          Presentacion(
            id: 3,
            nombre: 'Arroba 11.5 kg',
            factor: 11.5,
            seCompra: true,
            precioVenta: 45,
          ),
          Presentacion(
            id: 6,
            nombre: '½ quintal 23 kg',
            factor: 23,
            seCompra: true,
            precioVenta: 88,
          ),
          Presentacion(
            id: 7,
            nombre: 'Quintal 46 kg',
            factor: 46,
            seCompra: true,
            precioVenta: 172,
          ),
          saco,
        ],
      ),
    );
    comprar(granel.id, saco, 3, 495);
    _vendidoAntes(granel.id, kilo, 12.5);

    // 2. Ya empaquetado: se compra por fardo y se vende por bolsa.
    const fardo = Presentacion(
      id: 2,
      nombre: 'Fardo x 10',
      factor: 10,
      codigoSunat: 'BE',
      seCompra: true,
      precioVenta: 235,
      codigoBarras: '7750000000021',
    );
    const bolsa = Presentacion(
      id: 1,
      nombre: 'Unidad',
      factor: 1,
      precioVenta: 24.9,
      codigoBarras: '7750000000014',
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
    _vendidoAntes(empaquetado.id, bolsa, 3);

    // 3. Caja de galletas: se vende por paquete, six pack o caja.
    const caja = Presentacion(
      id: 3,
      nombre: 'Caja x 48',
      factor: 48,
      codigoSunat: 'BX',
      seCompra: true,
      precioVenta: 34,
      codigoBarras: '7750000000045',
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
          Presentacion(
            id: 1,
            nombre: 'Unidad',
            factor: 1,
            precioVenta: 0.8,
            codigoBarras: '7750000000038',
          ),
          sixPack,
          caja,
        ],
      ),
    );
    comprar(galletas.id, caja, 5, 135);
    _vendidoAntes(galletas.id, sixPack, 4);
  }

  /// Una salida de ejemplo para que el kardex no empiece solo con compras.
  void _vendidoAntes(int id, Presentacion presentacion, double cantidad) =>
      despachar([
        LineaVenta(
          productoId: id,
          presentacion: presentacion,
          cantidad: cantidad,
          precio: presentacion.precioVenta,
        ),
      ]);
}
