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

  /// Lanza [ApiException] si no se puede ingresar. Con [recordar] guarda el
  /// correo y la clave en el teléfono para volver a entrar con la huella; sin
  /// él se borra lo que hubiera guardado.
  Future<void> ingresar(String email, String password, {bool recordar = false});

  /// El correo que dejó guardado "Recordarme"; null si no hay.
  Future<String?> correoRecordado();

  /// Hay una clave guardada y el teléfono puede pedir la huella.
  Future<bool> puedeEntrarConHuella();

  /// Pide la huella y, si es la correcta, ingresa con lo guardado. false: no se
  /// puso la huella (se canceló). Lanza [ApiException] si el servidor no deja
  /// ingresar.
  Future<bool> ingresarConHuella();

  Future<void> salir();

  Future<void> cambiarServidor(String direccion);

  /// Cambia el nombre de la propia cuenta.
  Future<void> actualizarPerfil(String nombre);

  Future<void> cambiarClave(String actual, String nueva);

  /// El plan de su bodega y lo que lleva usado.
  Future<PlanBodega> plan();
}
