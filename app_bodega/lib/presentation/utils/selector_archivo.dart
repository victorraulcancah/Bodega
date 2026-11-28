import 'package:file_selector/file_selector.dart';

import '../../domain/entities/facturacion.dart';

/// Elegir un archivo del teléfono. Devuelve null si se cierra. [elegir] se puede
/// cambiar en las pruebas (el selector no corre en ellas).
class SelectorArchivo {
  SelectorArchivo._();

  static Future<ArchivoElegido?> Function() elegir = _abrir;

  static Future<ArchivoElegido?> _abrir() async {
    // Sin filtro: Android no reconoce el tipo de un .pem. Lo revisa el servidor.
    final archivo = await openFile();
    if (archivo == null) return null;

    return ArchivoElegido(archivo.name, await archivo.readAsBytes());
  }
}
