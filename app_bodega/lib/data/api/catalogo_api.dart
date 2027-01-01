import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import '../../core/paginas.dart';
import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/entities/producto.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../../domain/repositories/copia_catalogo.dart';
import 'mapeos.dart';

class CatalogoApi extends ChangeNotifier implements CatalogoRepository {
  CatalogoApi(this._api, {this._copia});

  /// Sube si cambia lo que se guarda.
  static const _versionCopia = 1;

  final ApiClient _api;
  final CopiaCatalogo? _copia;

  /// De quién es la copia guardada: nadie más la usa. Sin dueño no se guarda.
  String? dueno;

  /// La hora del servidor en la última carga; null si no la da o no hubo.
  String? _marca;
  DateTime? _guardada;

  /// Cada producto como llegó, para guardarlo.
  Map<int, Json> _crudos = {};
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
      if (_marca == null) await _abrirCopia();
      if (_marca == null || !await _traerCambios()) await _traerTodo();
      await _cargarClasificaciones();
      await _guardarCopia();
    } on ApiException catch (e) {
      _error = e.mensaje;
    } finally {
      _cargando = false;
      notifyListeners();
    }
  }

  /// Los productos que dé esa consulta, juntando sus páginas, con lo que el
  /// servidor dice en la primera: la hora y cuántos hay en total.
  Future<({List<Json> filas, String? ahora, int? activos})> _pedirProductos([
    Map<String, String> consulta = const {},
  ]) async {
    final filas = <Json>[];
    String? ahora;
    int? activos;
    var pagina = 1;
    var ultima = 1;
    do {
      final respuesta = await _api.obtener('productos', {
        ...consulta,
        'por_pagina': '200',
        'page': '$pagina',
      });
      if (pagina == 1) {
        ahora = respuesta['ahora'] as String?;
        activos = respuesta['activos'] as int?;
      }
      filas.addAll(lista(respuesta['data']));
      ultima = (respuesta['meta'] as Json?)?['last_page'] as int? ?? 1;
    } while (pagina++ < ultima);
    return (filas: filas, ahora: ahora, activos: activos);
  }

  Future<void> _traerTodo() async {
    final todo = await _pedirProductos();
    _poner(todo.filas);
    _marca = todo.ahora;
  }

  /// Solo lo cambiado desde la última vez. false: no cuadra (se eliminó algo) y
  /// hay que pedirlo todo.
  Future<bool> _traerCambios() async {
    final cambios = await _pedirProductos({'desde': _marca!});
    if (cambios.filas.isNotEmpty) {
      final porId = {..._crudos};
      for (final fila in cambios.filas) {
        porId[fila['id'] as int] = fila;
      }
      _poner(porId.values);
      _ordenar();
    }
    if (cambios.activos != _crudos.length) return false;
    _marca = cambios.ahora;
    return true;
  }

  void _poner(Iterable<Json> filas) {
    final productos = [for (final fila in filas) productoDe(fila)];
    _crudos = {for (final fila in filas) fila['id'] as int: fila};
    _productos = productos;
  }

  void _ordenar() => _productos.sort(
    (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
  );

  /// Lo guardado la vez anterior, para mostrarlo ya y pedir solo lo nuevo.
  Future<void> _abrirCopia() async {
    final texto = await _copia?.leer();
    if (texto == null || dueno == null) return;
    try {
      final copia = jsonDecode(texto) as Json;
      if (copia['version'] != _versionCopia || copia['dueno'] != dueno) return;
      _poner(lista(copia['productos']));
      _marca = copia['marca'] as String;
      notifyListeners();
    } catch (_) {
      // Un archivo dañado no estorba: se pide todo.
      _poner(const []);
      _marca = null;
    }
  }

  /// Como mucho una vez por minuto: si queda atrasada, la próxima vez se piden
  /// los cambios desde su hora.
  Future<void> _guardarCopia() async {
    final copia = _copia;
    final antes = _guardada;
    if (copia == null || dueno == null || _marca == null || _cerrado) return;
    if (antes != null && DateTime.now().difference(antes).inSeconds < 60) {
      return;
    }

    _guardada = DateTime.now();
    await copia.guardar(
      jsonEncode({
        'version': _versionCopia,
        'dueno': dueno,
        'marca': _marca,
        'productos': _crudos.values.toList(),
      }),
    );
  }

  /// Al salir de la sesión.
  Future<void> olvidar() async => _copia?.borrar();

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
      _guardar(respuesta['data'] as Json);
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
      _guardar(respuesta['data'] as Json);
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
    return _guardar(respuesta['data'] as Json);
  }

  @override
  Future<Producto> asignarCodigo(int presentacionId, String codigo) async {
    final respuesta = await _api.reemplazar(
      'presentaciones/$presentacionId/codigo',
      {'codigo_barras': codigo},
    );
    return _guardar(respuesta['data'] as Json);
  }

  @override
  Future<Producto> actualizar(int id, NuevoProducto datos) async {
    final respuesta = await _api.reemplazar(
      'productos/$id',
      nuevoProductoAJson(datos),
    );
    return _guardar(respuesta['data'] as Json);
  }

  @override
  Future<void> eliminar(int id) async {
    await _api.eliminar('productos/$id');
    _crudos.remove(id);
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
    return _guardar(respuesta['data'] as Json);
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
    return _guardar(respuesta['data'] as Json);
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
  Producto _guardar(Json fila) {
    final producto = productoDe(fila);
    _crudos[producto.id] = fila;
    _productos = [
      for (final p in _productos)
        if (p.id != producto.id) p,
      producto,
    ];
    _ordenar();
    notifyListeners();
    return producto;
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
