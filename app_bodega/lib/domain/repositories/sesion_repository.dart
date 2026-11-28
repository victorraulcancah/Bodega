import 'package:flutter/foundation.dart';

import '../entities/sesion.dart';

/// La sesión de quien usa la app.
abstract class SesionRepository implements Listenable {
  /// null mientras no se haya ingresado.
  Usuario? get usuario;

  /// Se está revisando la sesión guardada.
  bool get restaurando;

  /// Hay una sesión guardada pero no se pudo hablar con el servidor.
  bool get sinConexion;

  /// Por qué se cerró la sesión, o qué falló.
  String? get aviso;

  String get servidor;

  Future<void> restaurar();

  /// Lanza [ApiException] si no se puede ingresar.
  Future<void> ingresar(String email, String password);

  Future<void> salir();

  Future<void> cambiarServidor(String direccion);

  /// Cambia el nombre de la propia cuenta.
  Future<void> actualizarPerfil(String nombre);

  Future<void> cambiarClave(String actual, String nueva);
}
