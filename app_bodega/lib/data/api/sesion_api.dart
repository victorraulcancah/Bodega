import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/security/huella.dart';
import '../../domain/entities/sesion.dart';
import '../../domain/repositories/sesion_repository.dart';
import 'mapeos.dart';

class SesionApi extends ChangeNotifier implements SesionRepository {
  SesionApi(this._api, {this.huella}) {
    _api.alPerderSesion = (motivo) {
      _usuario = null;
      _aviso = motivo.mensaje;
      notifyListeners();
    };
  }

  static const _claveCorreo = 'recordar_correo';
  static const _claveClave = 'recordar_clave';

  final ApiClient _api;

  /// null: este teléfono no se pregunta por la huella.
  final Huella? huella;
  Usuario? _usuario;
  bool _restaurando = true;
  bool _sinConexion = false;
  String? _aviso;

  @override
  Usuario? get usuario => _usuario;

  @override
  bool get restaurando => _restaurando;

  @override
  bool get sinConexion => _sinConexion;

  @override
  String? get aviso => _aviso;

  @override
  String get servidor => _api.servidor;

  @override
  Future<void> restaurar() async {
    _restaurando = true;
    _sinConexion = false;
    _aviso = null;
    notifyListeners();

    try {
      await _api.iniciar();
      if (_api.tieneToken) {
        final respuesta = await _api.obtener('auth/me');
        _usuario = usuarioDe(respuesta['data'] as Json);
      }
    } on ApiException catch (e) {
      _aviso = e.mensaje;
      // Sin conexión se conserva la sesión para reintentar.
      _sinConexion = !e.cierraSesion && _api.tieneToken;
    } finally {
      _restaurando = false;
      notifyListeners();
    }
  }

  @override
  Future<void> ingresar(
    String email,
    String password, {
    bool recordar = false,
  }) async {
    final respuesta = await _api.ingresar(email.trim(), password);
    await _api.guardarToken(respuesta['token'] as String);
    final usuario = usuarioDe(respuesta['usuario'] as Json);

    if (usuario.rol == 'superadmin') {
      await _api.cerrarSesion();
      throw const ApiException(
        'Esta app es para las bodegas. El administrador usa el panel web.',
      );
    }

    // Recién ahora que sabemos que entra: nunca se guarda una clave mala.
    await _api.almacen.guardar(_claveCorreo, recordar ? email.trim() : null);
    await _api.almacen.guardar(_claveClave, recordar ? password : null);

    _usuario = usuario;
    _aviso = null;
    _sinConexion = false;
    notifyListeners();
  }

  @override
  Future<String?> correoRecordado() => _api.almacen.leer(_claveCorreo);

  @override
  Future<bool> puedeEntrarConHuella() async {
    final huella = this.huella;
    if (huella == null) return false;

    return await _api.almacen.leer(_claveClave) != null &&
        await huella.disponible;
  }

  @override
  Future<bool> ingresarConHuella() async {
    final huella = this.huella;
    final correo = await _api.almacen.leer(_claveCorreo);
    final clave = await _api.almacen.leer(_claveClave);
    if (huella == null || correo == null || clave == null) {
      throw const ApiException('Ingresa con tu correo y tu clave.');
    }
    if (!await huella.verificar('Ingresa a tu bodega')) return false;

    try {
      await ingresar(correo, clave, recordar: true);
    } on ApiException catch (e) {
      // La clave cambió: lo guardado ya no sirve.
      if (e.codigo == null && (e.estado == 401 || e.estado == 422)) {
        await _api.almacen.guardar(_claveClave, null);
        throw const ApiException(
          'Tu clave cambió. Ingresa con tu correo y tu clave.',
        );
      }
      rethrow;
    }

    return true;
  }

  @override
  Future<void> salir() async {
    _usuario = null;
    _aviso = null;
    _sinConexion = false;
    notifyListeners();
    await _api.cerrarSesion();
  }

  @override
  Future<void> actualizarPerfil(String nombre) async {
    final respuesta = await _api.reemplazar('auth/perfil', {'name': nombre});
    _usuario = usuarioDe(respuesta['data'] as Json);
    notifyListeners();
  }

  @override
  Future<void> cambiarClave(String actual, String nueva) =>
      _api.reemplazar('auth/password', {'actual': actual, 'password': nueva});

  @override
  Future<PlanBodega> plan() async =>
      planDe((await _api.obtener('plan'))['data'] as Json);

  @override
  Future<void> cambiarServidor(String direccion) async {
    await _api.cambiarServidor(direccion);
    notifyListeners();
  }
}
