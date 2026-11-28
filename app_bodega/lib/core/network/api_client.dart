import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../constants/app_constants.dart';
import '../storage/almacen.dart';
import 'api_exception.dart';

typedef Json = Map<String, dynamic>;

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

  Future<Json> enviar(String ruta, Object cuerpo) =>
      _pedir('POST', ruta, cuerpo: cuerpo);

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
  }) async {
    final uri = _uri(ruta, consulta);
    final usado = _token;

    try {
      var respuesta = await _mandar(metodo, uri, token: usado, cuerpo: cuerpo);

      if (respuesta.statusCode == 401 && usado != null) {
        // Si otra petición ya lo renovó, basta con reintentar.
        if (usado == _token) await _renovar();
        respuesta = await _mandar(metodo, uri, token: _token, cuerpo: cuerpo);
      }
      return _leer(respuesta);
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
  }) async {
    final pedido = http.Request(metodo, uri)
      ..followRedirects = false
      ..headers.addAll({
        'Accept': 'application/json',
        if (cuerpo != null) 'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      });
    if (cuerpo != null) pedido.body = jsonEncode(cuerpo);

    try {
      return await _http
          .send(pedido)
          .then(http.Response.fromStream)
          .timeout(espera);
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
