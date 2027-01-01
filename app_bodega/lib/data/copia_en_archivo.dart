import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../domain/repositories/copia_catalogo.dart';

/// El catálogo en un archivo privado de la app. Es solo para ir más rápido: si
/// algo falla se ignora y se pide todo al servidor.
class CopiaEnArchivo implements CopiaCatalogo {
  Future<File> _archivo() async {
    final carpeta = await getApplicationSupportDirectory();
    return File('${carpeta.path}/catalogo.json');
  }

  @override
  Future<String?> leer() async {
    try {
      final archivo = await _archivo();
      return await archivo.exists() ? await archivo.readAsString() : null;
    } on Exception {
      return null;
    }
  }

  @override
  Future<void> guardar(String texto) async {
    try {
      final archivo = await _archivo();
      // Aparte y luego renombrado, para no dejarlo a medias.
      final nuevo = File('${archivo.path}.nuevo');
      await nuevo.writeAsString(texto, flush: true);
      await nuevo.rename(archivo.path);
    } on Exception {
      // Se volverá a intentar en la próxima carga.
    }
  }

  @override
  Future<void> borrar() async {
    try {
      final archivo = await _archivo();
      if (await archivo.exists()) await archivo.delete();
    } on Exception {
      // Otro usuario no la lee: lleva dueño.
    }
  }
}
