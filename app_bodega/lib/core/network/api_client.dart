import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../constants/app_constants.dart';
import '../storage/almacen.dart';
import 'api_exception.dart';

typedef Json = Map<String, dynamic>;

/// Un archivo que se sube.
typedef Adjunto = ({String nombre, Uint8List bytes});

class _Formulario {
  const _Formulario(this.campos, this.archivos);

  final Map<String, String> campos;
  final Map<String, Adjunto> archivos;
}

/// La única puerta hacia la API: pone el token, lo renueva cuando vence y
/// convierte los errores en [ApiException].
class ApiClient {
  ApiClient({
    required this.almacen,
    http.Client? cliente,
    String? servidorPorDefecto,
    this.espera = const Duration(seconds: 20),
  }) : _http = cliente ?? http.Client(),
       _servidor = servidorPorDefecto ?? AppConstants.apiUrl;

  static const _claveToken = 'token';
  static const _claveServidor = 'servidor';

  final Almacen almacen;
  final http.Client _http;
  final Duration espera;

  String _servidor;
  String? _token;

  /// Se llama cuando el servidor ya no acepta la sesión.
  void Function(ApiException motivo)? alPerderSesion;

  String get servidor => _servidor;
  bool get tieneToken => _token != null;

  Future<void> iniciar() async {
    _servidor = await almacen.leer(_claveServidor) ?? _servidor;
    _token = await almacen.leer(_claveToken);
  }

  Future<void> guardarToken(String? token) async {
    _token = token;
    await almacen.guardar(_claveToken, token);
  }

  /// "192.168.1.5:8000" → "http://192.168.1.5:8000/api".
  static String normalizarServidor(String texto) {
    var url = texto.trim().replaceAll(RegExp(r'/+$'), '');
    if (url.isEmpty) {
      throw const ApiException('Escribe la dirección del servidor.');
    }
    if (!url.contains('://')) url = 'http://$url';

    final uri = Uri.tryParse(url);
    if (uri == null ||
        !{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty) {
      throw const ApiException('La dirección del servidor no es válida.');
    }
    return uri.path.endsWith('/api') ? url : '$url/api';
  }

  Future<void> cambiarServidor(String texto) async {
    final nuevo = normalizarServidor(texto);
    if (nuevo == _servidor) return;

    // El token es de un servidor: nunca se envía a otro.
    await guardarToken(null);
    _servidor = nuevo;
    await almacen.guardar(_claveServidor, nuevo);
  }

  Future<Json> obtener(String ruta, [Map<String, String>? consulta]) =>
      _pedir('GET', ruta, consulta: consulta);

  /// Todas las filas de una lista que llega por páginas, para lo que se
  /// necesita completo (productos, clientes).
  Future<List<Json>> obtenerTodo(
    String ruta, [
    Map<String, String> consulta = const {},
  ]) async {
    final filas = <Json>[];
    var pagina = 1;
    var ultima = 1;
    do {
      final respuesta = await obtener(ruta, {
        ...consulta,
        'por_pagina': '200',
        'page': '$pagina',
      });
      filas.addAll((respuesta['data'] as List).cast<Json>());
      ultima = (respuesta['meta'] as Json?)?['last_page'] as int? ?? 1;
    } while (pagina++ < ultima);
    return filas;
  }

  /// Con [espera] para lo que demora más de lo normal.
  Future<Json> enviar(String ruta, Object cuerpo, {Duration? espera}) =>
      _pedir('POST', ruta, cuerpo: cuerpo, espera: espera);

  /// Un formulario con archivos adjuntos.
  Future<Json> subir(
    String ruta,
    Map<String, String> campos, {
    Map<String, Adjunto> archivos = const {},
  }) => _pedir('POST', ruta, cuerpo: _Formulario(campos, archivos));

  /// Los bytes de un PDF.
  Future<Uint8List> descargar(String ruta, [Map<String, String>? consulta]) {
    final uri = _uri(ruta, consulta);

    return _conSesion((token) => _mandar('GET', uri, token: token), (r) {
      final esPdf = r.headers['content-type']?.contains('pdf') ?? false;
      if (r.statusCode == 200 && esPdf) return r.bodyBytes;
      // Un error llega como JSON: _leer lo convierte y lo lanza.
      _leer(r);
      throw const ApiException('El servidor no envió el PDF.');
    });
  }

  Future<Json> reemplazar(String ruta, Object cuerpo) =>
      _pedir('PUT', ruta, cuerpo: cuerpo);

  Future<Json> eliminar(String ruta) => _pedir('DELETE', ruta);

  /// Ingreso: sin token y sin intentar renovar.
  Future<Json> ingresar(String email, String password) async {
    final respuesta = await _mandar(
      'POST',
      _uri('auth/login'),
      cuerpo: {'email': email, 'password': password},
    );
    return _leer(respuesta);
  }

  /// Anula el token en el servidor (si se puede) y lo borra del teléfono.
  Future<void> cerrarSesion() async {
    final token = _token;
    await guardarToken(null);
    if (token == null) return;

    try {
      await _mandar('POST', _uri('auth/logout'), token: token);
    } on ApiException {
      // Sin conexión: el token vence solo.
    }
  }

  Future<Json> _pedir(
    String metodo,
    String ruta, {
    Map<String, String>? consulta,
    Object? cuerpo,
    Duration? espera,
  }) {
    final uri = _uri(ruta, consulta);

    return _conSesion(
      (token) =>
          _mandar(metodo, uri, token: token, cuerpo: cuerpo, espera: espera),
      _leer,
    );
  }

  /// Hace el pedido con la sesión: renueva el token vencido y avisa si se perdió.
  Future<T> _conSesion<T>(
    Future<http.Response> Function(String? token) mandar,
    T Function(http.Response) leer,
  ) async {
    final usado = _token;

    try {
      var respuesta = await mandar(usado);

      if (respuesta.statusCode == 401 && usado != null) {
        // Si otra petición ya lo renovó, basta con reintentar.
        if (usado == _token) await _renovar();
        respuesta = await mandar(_token);
      }
      return leer(respuesta);
    } on ApiException catch (e) {
      if (e.cierraSesion && _token != null) {
        await guardarToken(null);
        alPerderSesion?.call(e);
      }
      rethrow;
    }
  }

  Future<void>? _renovando;

  /// Una sola renovación a la vez: renovar anula el token anterior.
  Future<void> _renovar() =>
      _renovando ??= _pedirRenovacion().whenComplete(() => _renovando = null);

  Future<void> _pedirRenovacion() async {
    final respuesta = await _mandar(
      'POST',
      _uri('auth/refresh'),
      token: _token,
    );
    final datos = _leer(respuesta);
    await guardarToken(datos['token'] as String);
  }

  Uri _uri(String ruta, [Map<String, String>? consulta]) {
    final uri = Uri.parse('$_servidor/$ruta');
    return consulta == null || consulta.isEmpty
        ? uri
        : uri.replace(queryParameters: consulta);
  }

  Future<http.Response> _mandar(
    String metodo,
    Uri uri, {
    String? token,
    Object? cuerpo,
    Duration? espera,
  }) async {
    // Se arma de nuevo en cada intento: un pedido enviado no se reutiliza.
    final http.BaseRequest pedido;
    if (cuerpo is _Formulario) {
      pedido = http.MultipartRequest(metodo, uri)
        ..fields.addAll(cuerpo.campos)
        ..files.addAll([
          for (final MapEntry(:key, :value) in cuerpo.archivos.entries)
            http.MultipartFile.fromBytes(
              key,
              value.bytes,
              filename: value.nombre,
            ),
        ]);
    } else {
      final simple = http.Request(metodo, uri);
      if (cuerpo != null) {
        simple.headers['Content-Type'] = 'application/json';
        simple.body = jsonEncode(cuerpo);
      }
      pedido = simple;
    }
    pedido
      ..followRedirects = false
      ..headers.addAll({
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      });
    try {
      return await _http
          .send(pedido)
          .then(http.Response.fromStream)
          .timeout(espera ?? this.espera);
    } catch (_) {
      // Con la dirección a la vista se nota si es la equivocada.
      throw ApiException(
        'No se pudo conectar con $_servidor. Revisa que el servidor esté '
        'encendido y tu conexión.',
      );
    }
  }

  Json _leer(http.Response respuesta) {
    final estado = respuesta.statusCode;
    if (estado == 204) return const {};

    Object? datos;
    try {
      datos = jsonDecode(utf8.decode(respuesta.bodyBytes));
    } on FormatException {
      datos = null;
    }

    if (estado >= 200 && estado < 300 && datos is Json) return datos;
    throw _error(estado, datos is Json ? datos : const {});
  }

  ApiException _error(int estado, Json datos) {
    final mensaje = datos['message'] as String?;
    final codigo = datos['codigo'] as String?;
    final errores = datos['errors'];

    final texto = switch (estado) {
      // El primer problema es el que se muestra.
      422 when errores is Map && errores.isNotEmpty =>
        (errores.values.first as List).first as String,
      401 => 'Tu sesión terminó. Ingresa de nuevo.',
      403 => mensaje ?? 'No tienes permiso para esta acción.',
      404 => 'No se encontró. Revisa la dirección del servidor.',
      429 => 'Demasiados intentos. Espera un minuto.',
      >= 500 => 'El servidor tuvo un problema. Inténtalo otra vez.',
      < 300 =>
        'El servidor no respondió como se esperaba. Revisa la dirección.',
      _ => mensaje ?? 'No se pudo completar la operación.',
    };

    return ApiException(texto, estado: estado, codigo: codigo);
  }
}
