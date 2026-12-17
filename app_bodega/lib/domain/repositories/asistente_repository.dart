/// Lo que contesta el asistente.
class RespuestaAsistente {
  final String texto;

  /// Qué se le puede preguntar a continuación.
  final List<String> sugerencias;

  /// El módulo donde se hace o se ve lo que contestó, si lo hay.
  final String? ir;

  /// La guía que se puede mostrar tocando la pantalla, si la hay.
  final String? muestrame;

  const RespuestaAsistente({
    required this.texto,
    this.sugerencias = const [],
    this.ir,
    this.muestrame,
  });
}

abstract interface class AsistenteRepository {
  /// [pregunta] vacía pide el saludo. [anterior] es lo último que contestó y
  /// [pantalla], el módulo en el que está la persona.
  Future<RespuestaAsistente> preguntar(
    String pregunta, {
    String anterior = '',
    String pantalla = '',
  });
}
