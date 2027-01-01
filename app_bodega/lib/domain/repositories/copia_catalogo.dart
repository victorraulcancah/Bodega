/// Donde queda el catálogo entre una apertura y otra de la app, para pedir
/// después solo lo que cambió.
abstract class CopiaCatalogo {
  Future<String?> leer();

  Future<void> guardar(String texto);

  Future<void> borrar();
}
