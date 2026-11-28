/// Algo que la API no pudo hacer, con el motivo para mostrar.
class ApiException implements Exception {
  final String mensaje;

  /// Código HTTP; null si ni siquiera se llegó al servidor.
  final int? estado;

  /// Identificador estable de los bloqueos ("suscripcion_vencida").
  final String? codigo;

  const ApiException(this.mensaje, {this.estado, this.codigo});

  static const _bloqueos = {
    'empresa_suspendida',
    'suscripcion_vencida',
    'usuario_inactivo',
    'sin_empresa',
  };

  /// Con estos errores ya no se puede seguir dentro de la app.
  bool get cierraSesion => estado == 401 || _bloqueos.contains(codigo);

  bool get sinConexion => estado == null;

  @override
  String toString() => mensaje;
}
