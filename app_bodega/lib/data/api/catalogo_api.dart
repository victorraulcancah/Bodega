import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import '../../core/paginas.dart';
import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/entities/producto.dart';
import '../../domain/repositories/catalogo_repository.dart';
import 'mapeos.dart';

class CatalogoApi extends ChangeNotifier implements CatalogoRepository {
  CatalogoApi(this._api);

  final ApiClient _api;
  List<Producto> _productos = [];
  List<Clasificacion> _marcas = [];
  List<Clasificacion> _categorias = [];
  bool _cargando = false;
  String? _error;
  bool _cerrado = false;

  @override
  List<Producto> get productos => List.unmodifiable(_productos);

  @override
  List<Clasificacion> get marcas => List.unmodifiable(_marcas);

  @override
  List<Clasificacion> get categorias => List.unmodifiable(_categorias);

  @override
  bool get cargando => _cargando;

  @override
  String? get error => _error;

  @override
  Future<void> cargar() async {
    _cargando = true;
    _error = null;
    notifyListeners();

    try {
      final productos = <Producto>[];
      var pagina = 1;
      var ultima = 1;
      do {
        final respuesta = await _api.obtener('productos', {
          'por_pagina': '200',
          'page': '$pagina',
        });
        productos.addAll(lista(respuesta['data']).map(productoDe));
        ultima = (respuesta['meta'] as Json?)?['last_page'] as int? ?? 1;
      } while (pagina++ < ultima);

      _productos = productos;
      await _cargarClasificaciones();
    } on ApiException catch (e) {
      _error = e.mensaje;
    } finally {
      _cargando = false;
      notifyListeners();
    }
  }

  Future<void> _cargarClasificaciones() async {
    final respuestas = await Future.wait([
      for (final tipo in TipoClasificacion.values)
        _api.obtener('clasificaciones', {'tipo': tipo.name}),
    ]);
    _marcas = lista(respuestas[TipoClasificacion.marca.index]['data'])
        .map(clasificacionDe)
        .toList();
    _categorias = lista(respuestas[TipoClasificacion.categoria.index]['data'])
        .map(clasificacionDe)
        .toList();
  }

  @override
  Producto? producto(int id) {
    for (final p in _productos) {
      if (p.id == id) return p;
    }
    return null;
  }

  Hallazgo? _enMemoria(String codigo) {
    for (final producto in _productos) {
      for (final presentacion in producto.presentaciones) {
        if (presentacion.codigoBarras == codigo) {
          return (producto: producto, presentacion: presentacion);
        }
      }
    }
    return null;
  }

  @override
  Future<Hallazgo?> buscarPorCodigo(String codigo) async {
    final buscado = codigo.trim();
    if (buscado.isEmpty) return null;

    final conocido = _enMemoria(buscado);
    if (conocido != null) return conocido;

    // Pudo registrarse desde otro teléfono.
    try {
      final respuesta = await _api.obtener(
        'productos/codigo/${Uri.encodeComponent(buscado)}',
      );
      _guardar(productoDe(respuesta['data'] as Json));
    } on ApiException catch (e) {
      if (e.estado == 404) return null;
      rethrow;
    }
    return _enMemoria(buscado);
  }

  @override
  Future<void> refrescar(Iterable<int> ids) async {
    for (final id in ids.toSet()) {
      final respuesta = await _api.obtener('productos/$id');
      _guardar(productoDe(respuesta['data'] as Json));
    }
  }

  @override
  Future<List<Movimiento>> movimientos(int productoId) async {
    final respuesta = await _api.obtener('productos/$productoId/movimientos', {
      'por_pagina': '50',
    });
    return lista(respuesta['data']).map(movimientoDe).toList();
  }

  @override
  Future<Clasificacion> crearClasificacion(
    TipoClasificacion tipo,
    String nombre, {
    int? padreId,
  }) async {
    final respuesta = await _api.enviar('clasificaciones', {
      'tipo': tipo.name,
      'nombre': nombre,
      'padre_id': padreId,
    });
    await _cargarClasificaciones();
    notifyListeners();
    return clasificacionDe(respuesta['data'] as Json);
  }

  @override
  Future<Producto> crear(NuevoProducto nuevo) async {
    final respuesta = await _api.enviar('productos', nuevoProductoAJson(nuevo));
    final producto = productoDe(respuesta['data'] as Json);
    _guardar(producto);
    return producto;
  }

  @override
  Future<Producto> asignarCodigo(int presentacionId, String codigo) async {
    final respuesta = await _api.reemplazar(
      'presentaciones/$presentacionId/codigo',
      {'codigo_barras': codigo},
    );
    final producto = productoDe(respuesta['data'] as Json);
    _guardar(producto);
    return producto;
  }

  @override
  Future<Producto> actualizar(int id, NuevoProducto datos) async {
    final respuesta = await _api.reemplazar(
      'productos/$id',
      nuevoProductoAJson(datos),
    );
    final producto = productoDe(respuesta['data'] as Json);
    _guardar(producto);
    return producto;
  }

  @override
  Future<void> eliminar(int id) async {
    await _api.eliminar('productos/$id');
    _productos = [
      for (final p in _productos)
        if (p.id != id) p,
    ];
    notifyListeners();
  }

  @override
  Future<Producto> cambiarPrecio(int presentacionId, double precio) async {
    final respuesta = await _api.reemplazar(
      'presentaciones/$presentacionId/precio',
      {'precio_venta': precio},
    );
    final producto = productoDe(respuesta['data'] as Json);
    _guardar(producto);
    return producto;
  }

  @override
  Future<Producto> ajustar(
    int productoId,
    double contado,
    String motivo,
  ) async {
    final respuesta = await _api.enviar('productos/$productoId/ajustes', {
      'stock': contado,
      'motivo': motivo,
    });
    final producto = productoDe(respuesta['data'] as Json);
    _guardar(producto);
    return producto;
  }

  @override
  Future<List<Movimiento>> kardex({
    DateTime? desde,
    DateTime? hasta,
    TipoMovimiento? tipo,
    int? productoId,
    int pagina = 1,
  }) async {
    final respuesta = await _api.obtener('movimientos', {
      if (desde != null) 'desde': fechaApi(desde),
      if (hasta != null) 'hasta': fechaApi(hasta),
      if (tipo != null) 'tipo': tipo.clave,
      if (productoId != null) 'producto_id': '$productoId',
      'por_pagina': '$filasPorPagina',
      'page': '$pagina',
    });
    return lista(respuesta['data']).map(movimientoDe).toList();
  }

  @override
  Future<ResumenAlmacen> almacen() async {
    final respuesta = await _api.obtener('almacen/resumen');
    return resumenAlmacenDe(respuesta['data'] as Json);
  }

  @override
  Future<void> renombrarClasificacion(int id, String nombre) async {
    await _api.reemplazar('clasificaciones/$id', {'nombre': nombre});
    // El nombre nuevo se ve también en los productos.
    await cargar();
  }

  @override
  Future<void> eliminarClasificacion(int id) async {
    await _api.eliminar('clasificaciones/$id');
    await _cargarClasificaciones();
    notifyListeners();
  }

  /// Pone o reemplaza un producto, manteniendo el orden por nombre.
  void _guardar(Producto producto) {
    _productos = [
      for (final p in _productos)
        if (p.id != producto.id) p,
      producto,
    ]..sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()));
    notifyListeners();
  }

  @override
  void notifyListeners() {
    // Una respuesta puede llegar después de cerrar la sesión.
    if (!_cerrado) super.notifyListeners();
  }

  @override
  void dispose() {
    _cerrado = true;
    super.dispose();
  }
}
