import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../domain/entities/sesion.dart';
import '../../domain/repositories/sesion_repository.dart';
import 'mapeos.dart';

class SesionApi extends ChangeNotifier implements SesionRepository {
  SesionApi(this._api) {
    _api.alPerderSesion = (motivo) {
      _usuario = null;
      _aviso = motivo.mensaje;
      notifyListeners();
    };
  }

  final ApiClient _api;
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
  Future<void> ingresar(String email, String password) async {
    final respuesta = await _api.ingresar(email.trim(), password);
    await _api.guardarToken(respuesta['token'] as String);
    final usuario = usuarioDe(respuesta['usuario'] as Json);

    if (usuario.rol == 'superadmin') {
      await _api.cerrarSesion();
      throw const ApiException(
        'Esta app es para las bodegas. El administrador usa el panel web.',
      );
    }

    _usuario = usuario;
    _aviso = null;
    _sinConexion = false;
    notifyListeners();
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
  Future<void> cambiarServidor(String direccion) async {
    await _api.cambiarServidor(direccion);
    notifyListeners();
  }
}
