import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Donde se guarda lo que debe sobrevivir al cierre de la app.
abstract class Almacen {
  Future<String?> leer(String clave);

  /// Con [valor] en null se borra.
  Future<void> guardar(String clave, String? valor);
}

/// Cifrado por el sistema (Keystore en Android, Keychain en iOS): ahí va el
/// token de la sesión.
class AlmacenSeguro implements Almacen {
  static const _almacen = FlutterSecureStorage();

  @override
  Future<String?> leer(String clave) async {
    try {
      return await _almacen.read(key: clave);
    } catch (_) {
      // Si el sistema no puede descifrarlo, se pide ingresar de nuevo.
      return null;
    }
  }

  @override
  Future<void> guardar(String clave, String? valor) => valor == null
      ? _almacen.delete(key: clave)
      : _almacen.write(key: clave, value: valor);
}
